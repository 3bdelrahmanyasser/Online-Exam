from django.urls import include, path
from rest_framework.routers import DefaultRouter

from . import views

router = DefaultRouter()
router.register("exams", views.ExamViewSet, basename="exam")

urlpatterns = [
    path("questions/<int:pk>/", views.QuestionDetailView.as_view()),
    path("student/exams/", views.StudentExamListView.as_view()),
    path("student/exams/<int:pk>/start/", views.StartExamView.as_view()),
    path("attempts/<int:pk>/", views.AttemptView.as_view()),
    path("attempts/<int:pk>/save/", views.SaveAnswersView.as_view()),
    path("attempts/<int:pk>/submit/", views.SubmitView.as_view()),
    path("attempts/<int:pk>/result/", views.ResultView.as_view()),
    path("student/results/", views.StudentResultsView.as_view()),
    path("exams/<int:pk>/results/", views.ExamResultsView.as_view()),
    path("exams/<int:pk>/export/", views.ExamExportView.as_view()),
    path("", include(router.urls)),
]