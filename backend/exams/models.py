from django.conf import settings
from django.db import models


class Exam(models.Model):
    class Status(models.TextChoices):
        DRAFT = "draft", "Draft"
        PUBLISHED = "published", "Published"

    teacher = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="exams")
    title = models.CharField(max_length=200)
    subject = models.CharField(max_length=100)
    duration = models.PositiveIntegerField(help_text="minutes")
    start_time = models.DateTimeField()
    end_time = models.DateTimeField()
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.DRAFT)
    students = models.ManyToManyField(settings.AUTH_USER_MODEL, related_name="assigned_exams", blank=True)


class Question(models.Model):
    class Type(models.TextChoices):
        MCQ = "mcq", "Multiple choice"
        TRUE_FALSE = "true_false", "True / False"

    exam = models.ForeignKey(Exam, on_delete=models.CASCADE, related_name="questions")
    text = models.TextField()
    type = models.CharField(max_length=12, choices=Type.choices, default=Type.MCQ)
    choices = models.JSONField(default=list)
    correct_answer = models.CharField(max_length=300)
    mark = models.PositiveIntegerField(default=1)


class Attempt(models.Model):
    class Status(models.TextChoices):
        IN_PROGRESS = "in_progress", "In progress"
        SUBMITTED = "submitted", "Submitted"

    exam = models.ForeignKey(Exam, on_delete=models.CASCADE, related_name="attempts")
    student = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="attempts")
    start_time = models.DateTimeField(auto_now_add=True)
    deadline = models.DateTimeField()
    submit_time = models.DateTimeField(null=True, blank=True)
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.IN_PROGRESS)

    class Meta:
        unique_together = ("exam", "student")


class Answer(models.Model):
    attempt = models.ForeignKey(Attempt, on_delete=models.CASCADE, related_name="answers")
    question = models.ForeignKey(Question, on_delete=models.CASCADE)
    selected_answer = models.CharField(max_length=300, blank=True)

    class Meta:
        unique_together = ("attempt", "question")


class Result(models.Model):
    attempt = models.OneToOneField(Attempt, on_delete=models.CASCADE, related_name="result")
    score = models.FloatField()
    total = models.FloatField()
    percentage = models.FloatField()