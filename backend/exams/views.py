from datetime import timedelta

from django.db import IntegrityError
from django.http import HttpResponse
from django.utils import timezone
from rest_framework import generics, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import NotFound, ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from accounts.permissions import IsStudent, IsTeacher

from .exports import build_csv, build_xlsx
from .models import Attempt, Exam, Question, Result
from .serializers import ExamSerializer, QuestionSerializer
from .services import exam_results, finalize_if_expired, save_answers, submit_attempt


def require_draft(exam):
    if exam.status != Exam.Status.DRAFT:
        raise ValidationError({"detail": "A published exam cannot be changed."})


class ExamViewSet(viewsets.ModelViewSet):
    serializer_class = ExamSerializer
    permission_classes = [IsTeacher]

    def get_queryset(self):
        return Exam.objects.filter(teacher=self.request.user).order_by("-id")

    def perform_create(self, serializer):
        serializer.save(teacher=self.request.user)

    def perform_update(self, serializer):
        require_draft(serializer.instance)
        serializer.save()

    def perform_destroy(self, instance):
        if instance.attempts.exists():
            raise ValidationError({"detail": "This exam already has attempts and cannot be deleted."})
        instance.delete()

    @action(detail=True, methods=["get", "post"], url_path="questions")
    def questions(self, request, pk=None):
        exam = self.get_object()
        if request.method == "GET":
            return Response(QuestionSerializer(exam.questions.order_by("id"), many=True).data)
        require_draft(exam)
        ser = QuestionSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        ser.save(exam=exam)
        return Response(ser.data, status=201)

    @action(detail=True, methods=["post"])
    def publish(self, request, pk=None):
        exam = self.get_object()
        require_draft(exam)

        if not exam.questions.exists():
            raise ValidationError({"detail": "Add at least one question before publishing."})
        try:
            ids = {int(i) for i in (request.data.get("student_ids") or [])}
        except (TypeError, ValueError):
            raise ValidationError({"detail": "student_ids must be a list of numbers."})
        if not ids:
            raise ValidationError({"detail": "Choose at least one student."})
        students = User.objects.filter(id__in=ids, role="student", is_active=True)
        if students.count() != len(ids):
            raise ValidationError({"detail": "Some of the selected students are not valid."})
        if exam.end_time <= timezone.now():
            raise ValidationError({"detail": "The end time is already in the past."})

        exam.students.set(students)
        exam.status = Exam.Status.PUBLISHED
        exam.save()
        return Response(ExamSerializer(exam).data)


class QuestionDetailView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = QuestionSerializer
    permission_classes = [IsTeacher]

    def get_queryset(self):
        return Question.objects.filter(exam__teacher=self.request.user)

    def perform_update(self, serializer):
        require_draft(serializer.instance.exam)
        serializer.save()

    def perform_destroy(self, instance):
        require_draft(instance.exam)
        instance.delete()

# ---------------------------------------------------------------- Student


def exam_card(exam, attempt, now):
    if attempt:
        state = attempt.status  # "in_progress" or "submitted"
    elif now < exam.start_time:
        state = "upcoming"
    elif now >= exam.end_time:
        state = "closed"
    else:
        state = "open"
    return {
        "id": exam.id,
        "title": exam.title,
        "subject": exam.subject,
        "duration": exam.duration,
        "start_time": exam.start_time,
        "end_time": exam.end_time,
        "question_count": exam.questions.count(),
        "state": state,
        "attempt_id": attempt.id if attempt else None,
    }


def attempt_payload(attempt):
    exam = attempt.exam
    questions = [
        {"id": q.id, "text": q.text, "type": q.type, "choices": q.choices, "mark": q.mark}
        for q in exam.questions.order_by("id")
    ]
    answers = {str(a.question_id): a.selected_answer for a in attempt.answers.all()}
    return {
        "attempt_id": attempt.id,
        "status": attempt.status,
        "exam": {"id": exam.id, "title": exam.title, "subject": exam.subject, "duration": exam.duration},
        "deadline": attempt.deadline,
        "server_time": timezone.now(),
        "questions": questions,
        "answers": answers,
    }


def result_payload(result):
    attempt = result.attempt
    return {
        "attempt_id": attempt.id,
        "exam_id": attempt.exam_id,
        "exam_title": attempt.exam.title,
        "subject": attempt.exam.subject,
        "score": result.score,
        "total": result.total,
        "percentage": result.percentage,
        "submit_time": attempt.submit_time,
    }

def get_attempt(request, pk):
    attempt = Attempt.objects.filter(pk=pk, student=request.user).select_related("exam").first()
    if attempt is None:
        raise NotFound("Attempt not found.")
    finalize_if_expired(attempt)
    return attempt


class StudentExamListView(APIView):
    permission_classes = [IsStudent]

    def get(self, request):
        now = timezone.now()
        exams = Exam.objects.filter(students=request.user, status=Exam.Status.PUBLISHED).order_by("start_time")
        attempts = {a.exam_id: a for a in Attempt.objects.filter(student=request.user)}
        data = []
        for exam in exams:
            attempt = attempts.get(exam.id)
            if attempt:
                finalize_if_expired(attempt)
            data.append(exam_card(exam, attempt, now))
        return Response(data)


class StartExamView(APIView):
    permission_classes = [IsStudent]

    def post(self, request, pk):
        exam = Exam.objects.filter(pk=pk, status=Exam.Status.PUBLISHED, students=request.user).first()
        if exam is None:
            raise NotFound("This exam is not available for you.")

        attempt = Attempt.objects.filter(exam=exam, student=request.user).first()
        if attempt:
            finalize_if_expired(attempt)
            if attempt.status == Attempt.Status.SUBMITTED:
                raise ValidationError({"detail": "You already took this exam."})
        else:
            now = timezone.now()
            if now < exam.start_time:
                raise ValidationError({"detail": "The exam has not started yet."})
            if now >= exam.end_time:
                raise ValidationError({"detail": "The exam is closed."})
            deadline = min(now + timedelta(minutes=exam.duration), exam.end_time)
            try:
                attempt = Attempt.objects.create(exam=exam, student=request.user, deadline=deadline)
            except IntegrityError:
                attempt = Attempt.objects.get(exam=exam, student=request.user)
        return Response(attempt_payload(attempt))


class AttemptView(APIView):
    permission_classes = [IsStudent]

    def get(self, request, pk):
        return Response(attempt_payload(get_attempt(request, pk)))


class SaveAnswersView(APIView):
    permission_classes = [IsStudent]

    def put(self, request, pk):
        attempt = get_attempt(request, pk)
        if attempt.status == Attempt.Status.SUBMITTED:
            raise ValidationError({"detail": "The exam is already submitted."})
        save_answers(attempt, request.data.get("answers", {}))
        return Response({"saved": True})


class SubmitView(APIView):
    permission_classes = [IsStudent]

    def post(self, request, pk):
        attempt = get_attempt(request, pk)
        if attempt.status == Attempt.Status.IN_PROGRESS:
            answers = request.data.get("answers")
            if answers is not None:
                save_answers(attempt, answers)
            submit_attempt(attempt)
        return Response(result_payload(attempt.result))


class ResultView(APIView):
    permission_classes = [IsStudent]

    def get(self, request, pk):
        attempt = get_attempt(request, pk)
        if attempt.status != Attempt.Status.SUBMITTED:
            raise ValidationError({"detail": "The exam is not submitted yet."})
        return Response(result_payload(attempt.result))        


class StudentResultsView(APIView):
    permission_classes = [IsStudent]

    def get(self, request):
        for attempt in Attempt.objects.filter(student=request.user, status=Attempt.Status.IN_PROGRESS):
            finalize_if_expired(attempt)
        results = (
            Result.objects.filter(attempt__student=request.user)
            .select_related("attempt__exam")
            .order_by("-attempt__submit_time")
        )
        return Response([result_payload(r) for r in results])


# ---------------------------------------------------------------- Teacher results


def get_teacher_exam(request, pk):
    exam = Exam.objects.filter(pk=pk, teacher=request.user).first()
    if exam is None:
        raise NotFound("Exam not found.")
    return exam


class ExamResultsView(APIView):
    permission_classes = [IsTeacher]

    def get(self, request, pk):
        exam = get_teacher_exam(request, pk)
        rows, stats = exam_results(exam)
        return Response({
            "exam": {"id": exam.id, "title": exam.title, "subject": exam.subject},
            "rows": rows,
            "stats": stats,
        })


class ExamExportView(APIView):
    permission_classes = [IsTeacher]

    def get(self, request, pk):
        exam = get_teacher_exam(request, pk)
        kind = request.query_params.get("type", "csv").lower()
        if kind not in ("csv", "xlsx"):
            raise ValidationError({"detail": "type must be csv or xlsx."})
        rows, stats = exam_results(exam)
        if kind == "csv":
            content, content_type = build_csv(exam, rows, stats), "text/csv; charset=utf-8"
        else:
            content = build_xlsx(exam, rows, stats)
            content_type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        response = HttpResponse(content, content_type=content_type)
        response["Content-Disposition"] = f'attachment; filename="exam_{exam.id}_results.{kind}"'
        return response    