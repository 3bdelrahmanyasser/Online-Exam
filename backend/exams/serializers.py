from rest_framework import serializers

from .models import Exam, Question


class ExamSerializer(serializers.ModelSerializer):
    question_count = serializers.IntegerField(source="questions.count", read_only=True)
    student_count = serializers.IntegerField(source="students.count", read_only=True)

    class Meta:
        model = Exam
        fields = ("id", "title", "subject", "duration", "start_time", "end_time",
                  "status", "question_count", "student_count")
        read_only_fields = ("status",)

    def validate_title(self, value):
        value = value.strip()
        if not value:
            raise serializers.ValidationError("The title is required.")
        return value

    def validate_duration(self, value):
        if value < 1:
            raise serializers.ValidationError("The duration must be at least 1 minute.")
        return value

    def validate(self, attrs):
        start = attrs.get("start_time", getattr(self.instance, "start_time", None))
        end = attrs.get("end_time", getattr(self.instance, "end_time", None))
        if start and end and end <= start:
            raise serializers.ValidationError({"end_time": ["The end time must be after the start time."]})
        return attrs


class QuestionSerializer(serializers.ModelSerializer):
    class Meta:
        model = Question
        fields = ("id", "text", "type", "choices", "correct_answer", "mark")
        extra_kwargs = {"mark": {"min_value": 1}}

    def validate_text(self, value):
        value = value.strip()
        if not value:
            raise serializers.ValidationError("The question text is required.")
        return value

    def validate(self, attrs):
        inst = self.instance
        qtype = attrs.get("type", inst.type if inst else "mcq")
        choices = attrs.get("choices", inst.choices if inst else [])
        correct = attrs.get("correct_answer", inst.correct_answer if inst else "")

        if qtype == "true_false":
            choices = ["True", "False"]
        else:
            if not isinstance(choices, list):
                raise serializers.ValidationError({"choices": ["Choices must be a list."]})
            choices = [str(c).strip() for c in choices if str(c).strip()]
            if len(choices) < 2:
                raise serializers.ValidationError({"choices": ["Add at least 2 choices."]})
            if len(set(choices)) != len(choices):
                raise serializers.ValidationError({"choices": ["Choices must be different."]})

        if correct not in choices:
            raise serializers.ValidationError({"correct_answer": ["The correct answer must be one of the choices."]})

        attrs["choices"] = choices
        return attrs