from rest_framework import status, viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import User
from .permissions import IsAdminRole
from .serializers import UserSerializer
from django.conf import settings
from django.contrib.auth.password_validation import validate_password
from django.contrib.auth.tokens import default_token_generator
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.mail import send_mail
from django.utils.encoding import force_bytes, force_str
from django.utils.http import urlsafe_base64_decode, urlsafe_base64_encode


def user_data(user):
    return {"id": user.id, "name": user.name, "email": user.email, "role": user.role}


class LoginView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request):
        email = (request.data.get("email") or "").strip()
        password = request.data.get("password") or ""
        user = User.objects.filter(email__iexact=email).first() if email else None

        if user is None or not user.check_password(password):
            return Response({"detail": "Wrong email or password."}, status=status.HTTP_400_BAD_REQUEST)
        if not user.is_active:
            return Response({"detail": "Your account is deactivated, contact the administrator."},
                            status=status.HTTP_403_FORBIDDEN)

        token, _ = Token.objects.get_or_create(user=user)
        return Response({"token": token.key, "user": user_data(user)})


class LogoutView(APIView):
    def post(self, request):
        Token.objects.filter(user=request.user).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class MeView(APIView):
    def get(self, request):
        return Response(user_data(request.user))

class UserViewSet(viewsets.ModelViewSet):
    serializer_class = UserSerializer
    permission_classes = [IsAdminRole]

    def get_queryset(self):
        qs = User.objects.all().order_by("id")
        role = self.request.query_params.get("role")
        if role:
            qs = qs.filter(role=role)
        return qs

    def perform_update(self, serializer):
        if serializer.instance.pk == self.request.user.pk:
            if serializer.validated_data.get("is_active") is False:
                raise ValidationError({"detail": "You cannot deactivate your own account."})
            if serializer.validated_data.get("role", "admin") != "admin":
                raise ValidationError({"detail": "You cannot change your own role."})
        serializer.save()

    def perform_destroy(self, instance):
        if instance.pk == self.request.user.pk:
            raise ValidationError({"detail": "You cannot delete your own account."})
        instance.delete()

class PasswordResetRequestView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request):
        email = (request.data.get("email") or "").strip()
        user = User.objects.filter(email__iexact=email, is_active=True).first() if email else None
        if user is None:
            return Response({"detail": "This email is not registered."}, status=status.HTTP_404_NOT_FOUND)

        uid = urlsafe_base64_encode(force_bytes(user.pk))
        code = f"{uid}.{default_token_generator.make_token(user)}"
        send_mail(
            "Exam Platform: password reset code",
            f"Your password reset code is:\n\n{code}\n\nIf you did not ask for this, ignore this email.",
            settings.DEFAULT_FROM_EMAIL,
            [user.email],
        )
        return Response({"detail": "A reset code was sent to your email."})


class PasswordResetConfirmView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request):
        email = (request.data.get("email") or "").strip()
        code = (request.data.get("code") or "").strip()
        new_password = request.data.get("new_password") or ""

        user = None
        try:
            uid, token = code.split(".", 1)
            candidate = User.objects.get(pk=force_str(urlsafe_base64_decode(uid)))
            if candidate.email.lower() == email.lower() and default_token_generator.check_token(candidate, token):
                user = candidate
        except Exception:
            user = None

        if user is None:
            return Response({"detail": "The code is invalid or has expired."}, status=status.HTTP_400_BAD_REQUEST)

        try:
            validate_password(new_password)
        except DjangoValidationError as e:
            return Response({"detail": " ".join(e.messages)}, status=status.HTTP_400_BAD_REQUEST)

        user.set_password(new_password)
        user.save()
        Token.objects.filter(user=user).delete()
        return Response({"detail": "Your password was changed. You can log in now."})

class StudentListView(APIView):
    """Active students, so a Teacher can choose who may take an exam."""

    def get(self, request):
        if request.user.role not in ("teacher", "admin"):
            return Response({"detail": "You are not allowed to do this."}, status=status.HTTP_403_FORBIDDEN)
        students = User.objects.filter(role="student", is_active=True).order_by("name", "email")
        return Response([{"id": u.id, "name": u.name, "email": u.email} for u in students])    