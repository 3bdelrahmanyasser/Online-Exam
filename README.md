<div align="center">

# 🎓 Online Exam and Quiz Platform

**Teachers build and publish exams. Students take them against a server-side timer. Results appear instantly.**

![Flutter](https://img.shields.io/badge/Flutter-Material%203-02569B?logo=flutter&logoColor=white)
![Django](https://img.shields.io/badge/Django-REST%20API-092E20?logo=django&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-database-003B57?logo=sqlite&logoColor=white)
![Roles](https://img.shields.io/badge/roles-Student%20%7C%20Teacher%20%7C%20Admin-6750A4)
![Use cases](https://img.shields.io/badge/use%20cases-14%2F14-2E7D32)

</div>

---

## 📚 Contents

[Features](#-features) · [Architecture](#-architecture) · [Data model](#-data-model) · [Taking an exam](#-taking-an-exam) · [Lifecycle](#-lifecycle) · [API](#-api) · [Run it](#-run-it) · [Structure](#-project-structure)

---

## ✨ Features

All **14 use cases** of the analysis phase are implemented, in four groups: accounts, exam management, taking exams and results.

| Role | What they can do |
|------|------------------|
| 🛡️ **Admin** | Add, edit, deactivate and delete users. Assign the Student, Teacher or Admin role. |
| 👩‍🏫 **Teacher** | Create and edit draft exams. Add multiple-choice and true/false questions. Publish an exam to chosen students. See per-student results and statistics (average, highest, lowest). Export results to **Excel** or **CSV**. |
| 🎒 **Student** | See assigned exams with their state (open, upcoming, in progress, submitted, closed). Take an exam with a live countdown. Answers are saved automatically. See the result right after submitting. |
| 🔐 **Everyone** | Log in with email and password. Reset a forgotten password with a one-time code. |

<details>
<summary><b>🧠 Rules the system enforces</b> (click to open)</summary>

- An exam can be edited only while it is a **draft**. It cannot be deleted once students have attempts.
- Publishing needs at least one question, at least one active student and an end time in the future.
- **One attempt** per student per exam.
- The deadline of an attempt is `min(start + duration, exam end time)`.
- The countdown follows the **server clock**, not the phone clock.
- If the student leaves or the timer ends, the server **auto-submits** with the saved answers (10 s grace).
- **Correct answers are never sent** to the student before the result.
- Exports are protected against spreadsheet formula injection.

</details>

---

## 🏗️ Architecture

```mermaid
flowchart LR
  subgraph Client["Flutter app"]
    UI["Screens (Material 3)"] --> SS["Session (Provider)"] --> AP["Api (http)"]
  end
  AP -- "REST + Token" --> V
  subgraph Server["Django REST API"]
    V["Views / ViewSets"] --> P["Role permissions"]
    V --> SV["Services: scoring, auto-submit"]
    V --> SR["Serializers + validation"]
    SV --> DB[("SQLite")]
    SR --> DB
  end
  V -. "reset code" .-> EM["Email service (console)"]
```

---

## 🗄️ Data model

```mermaid
erDiagram
  USER ||--o{ EXAM : creates
  EXAM ||--o{ QUESTION : has
  EXAM }o--o{ USER : "assigned to"
  EXAM ||--o{ ATTEMPT : receives
  USER ||--o{ ATTEMPT : takes
  ATTEMPT ||--o{ ANSWER : contains
  QUESTION ||--o{ ANSWER : "answered in"
  ATTEMPT ||--o| RESULT : produces
  USER {
    string name
    string email
    string role
  }
  EXAM {
    string title
    string subject
    int duration
    datetime start_time
    datetime end_time
    string status
  }
  QUESTION {
    string text
    string type
    json choices
    string correct_answer
    int mark
  }
  ATTEMPT {
    datetime start_time
    datetime deadline
    datetime submit_time
    string status
  }
  ANSWER {
    string selected_answer
  }
  RESULT {
    float score
    float total
    float percentage
  }
```

---

## ⏱️ Taking an exam

```mermaid
sequenceDiagram
  actor S as Student
  participant App as Flutter app
  participant API as Django API
  participant DB as Database
  S->>App: Tap Start
  App->>API: POST /student/exams/id/start/
  API->>DB: Create attempt (deadline = min(now + duration, end_time))
  API-->>App: Questions (no correct answers) + deadline + server_time
  loop every 30 s
    App->>API: PUT /attempts/id/save/
    API->>DB: Save answers
  end
  alt Student submits or timer reaches 0
    App->>API: POST /attempts/id/submit/
    API->>DB: Score answers, store result
    API-->>App: Score and percentage
    App-->>S: Result screen
  end
```

---

## 🔄 Lifecycle

```mermaid
stateDiagram-v2
  direction LR
  state "Exam" as E {
    [*] --> Draft
    Draft --> Published: publish (questions + students + future end time)
    Draft --> [*]: delete
  }
  state "Attempt" as A {
    [*] --> InProgress: start
    InProgress --> Submitted: submit or deadline
  }
```

---

## 🔌 API

Base path `/api/`. Authentication uses a token: `Authorization: Token <key>`.

<details>
<summary><b>Endpoints</b> (click to open)</summary>

| Area | Endpoint | Who |
|------|----------|-----|
| Auth | `POST auth/login/` · `POST auth/logout/` · `GET auth/me/` | all |
| Auth | `POST auth/password-reset/` · `POST auth/password-reset/confirm/` | all |
| Users | `GET/POST users/` · `GET/PATCH/DELETE users/<id>/` | admin |
| Students | `GET students/` | teacher |
| Exams | `GET/POST exams/` · `GET/PATCH/DELETE exams/<id>/` | teacher |
| Questions | `GET/POST exams/<id>/questions/` · `PATCH/DELETE questions/<id>/` | teacher |
| Publish | `POST exams/<id>/publish/` | teacher |
| Results | `GET exams/<id>/results/` · `GET exams/<id>/export/?type=csv\|xlsx` | teacher |
| Taking | `GET student/exams/` · `POST student/exams/<id>/start/` | student |
| Taking | `GET attempts/<id>/` · `PUT attempts/<id>/save/` · `POST attempts/<id>/submit/` | student |
| Results | `GET attempts/<id>/result/` · `GET student/results/` | student |

</details>

---

## 🚀 Run it

### Backend (Django)

```
cd backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python manage.py migrate
python manage.py createsuperuser
python manage.py runserver
```

- Log in by **email**. The superuser is the Admin. Create a Teacher and a Student from the Admin screen.
- Password-reset codes are printed in the `runserver` console, so no real email is sent.

### App (Flutter)

```
cd app
flutter pub get
flutter run
```

- The Android emulator reaches the backend at `http://10.0.2.2:8000` (default). Chrome and desktop use `http://127.0.0.1:8000`.
- The server address can be changed from the ⚙️ icon on the login screen.
- Android needs the INTERNET permission and `usesCleartextTraffic="true"` in `AndroidManifest.xml` (already set).

### 🎬 Demo flow

1. **Admin** creates a Teacher and a Student.
2. **Teacher** creates an exam, adds questions and publishes it to the student.
3. **Student** starts the exam, answers and submits (or lets the timer end).
4. **Teacher** opens **Results** and exports Excel or CSV.

---

## 🧱 Project structure

```
exam_platform/
├── backend/               Django REST API
│   ├── config/            settings, urls
│   ├── accounts/          users, roles, auth, password reset
│   └── exams/             exams, questions, attempts, results, export
└── app/                   Flutter app
    └── lib/
        ├── api.dart       HTTP client
        ├── session.dart   login state (Provider)
        ├── theme.dart     Material 3 theme
        └── screens/       admin, teacher and student screens
```

---

## 📝 Notes

- Development settings only (`DEBUG = True`, `ALLOWED_HOSTS = ["*"]`, the default Django `SECRET_KEY`). Not for production.
- Built for the Software Engineering course (SAD301) at Benha National University.
