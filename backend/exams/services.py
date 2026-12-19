from datetime import timedelta

from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import ValidationError

from .models import Answer, Attempt, Result

# Extra seconds allowed after the deadline, so the last auto-save/submit from the app still counts.
GRACE = timedelta(seconds=10)


def save_answers(attempt, answers):
    """answers = {"<question id>": "<selected choice>"}. An empty value clears the answer."""
    if not isinstance(answers, dict):
        raise ValidationError({"detail": "answers must be an object."})
    questions = {q.id: q for q in attempt.exam.questions.all()}

    with transaction.atomic():
        for key, value in answers.items():
            try:
                question = questions.get(int(key))
            except (TypeError, ValueError):
                question = None
            if question is None:
                raise ValidationError({"detail": f"Question {key} is not part of this exam."})
            if value in (None, ""):
                attempt.answers.filter(question=question).delete()
                continue
            if value not in question.choices:
                raise ValidationError({"detail": f"The answer for question {key} is not one of its choices."})
            Answer.objects.update_or_create(
                attempt=attempt, question=question, defaults={"selected_answer": value}
            )


def submit_attempt(attempt, when=None):
    """Correct the answers, save the Result and close the attempt."""
    if attempt.status == Attempt.Status.SUBMITTED:
        return attempt.result

    chosen = {a.question_id: a.selected_answer for a in attempt.answers.all()}
    score = 0
    total = 0
    for q in attempt.exam.questions.all():
        total += q.mark
        if chosen.get(q.id) == q.correct_answer:
            score += q.mark
    percentage = round(score / total * 100, 2) if total else 0

    with transaction.atomic():
        result, _ = Result.objects.update_or_create(
            attempt=attempt,
            defaults={"score": score, "total": total, "percentage": percentage},
        )
        attempt.status = Attempt.Status.SUBMITTED
        attempt.submit_time = when or timezone.now()
        attempt.save()
    return result


def finalize_if_expired(attempt):
    """Auto-submit when the time is over (checked every time the attempt is touched)."""
    if attempt.status == Attempt.Status.IN_PROGRESS and timezone.now() > attempt.deadline + GRACE:
        submit_attempt(attempt, when=attempt.deadline)

def exam_results(exam):
    """One row for every student assigned to the exam, plus the statistics of the submitted ones."""
    for attempt in exam.attempts.filter(status=Attempt.Status.IN_PROGRESS):
        finalize_if_expired(attempt)

    attempts = {a.student_id: a for a in exam.attempts.select_related("result")}
    rows = []
    for student in exam.students.order_by("name", "email"):
        row = {
            "student_id": student.id,
            "name": student.name,
            "email": student.email,
            "status": "not_started",
            "score": None,
            "total": None,
            "percentage": None,
            "submit_time": None,
        }
        attempt = attempts.get(student.id)
        if attempt:
            row["status"] = attempt.status
            if attempt.status == Attempt.Status.SUBMITTED:
                row["score"] = attempt.result.score
                row["total"] = attempt.result.total
                row["percentage"] = attempt.result.percentage
                row["submit_time"] = attempt.submit_time
        rows.append(row)

    done = [r["percentage"] for r in rows if r["percentage"] is not None]
    stats = {
        "assigned": len(rows),
        "submitted": len(done),
        "average": round(sum(done) / len(done), 2) if done else None,
        "highest": max(done) if done else None,
        "lowest": min(done) if done else None,
    }
    return rows, stats

