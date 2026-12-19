<p align="center">
  <img src="docs/banner.svg" alt="Online Exam and Quiz Platform" width="100%">
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Material%203-02569B?logo=flutter&logoColor=white">
  <img alt="Django" src="https://img.shields.io/badge/Django-REST%20API-092E20?logo=django&logoColor=white">
  <img alt="SQLite" src="https://img.shields.io/badge/SQLite-database-003B57?logo=sqlite&logoColor=white">
  <img alt="Use cases" src="https://img.shields.io/badge/use%20cases-14%2F14-2E7D32">
</p>

<p align="center">
  Teachers build and publish exams. Students take them against a <b>server-side timer</b>.<br>
  Results, statistics and Excel / CSV export are ready the moment an exam ends.
</p>

<p align="center">
  <a href="#-highlights">Highlights</a> ·
  <a href="#-quick-start">Quick start</a> ·
  <a href="#-how-it-works">How it works</a> ·
  <a href="#-data-model">Data model</a> ·
  <a href="#-api">API</a> ·
  <a href="#-project-structure">Structure</a>
</p>

---

## ✨ Highlights

<table>
  <tr>
    <td width="33%" valign="top">
      <h3>⏱️ Fair timer</h3>
      The countdown follows the <b>server clock</b>, not the phone. When time ends the server auto-submits the saved answers.
    </td>
    <td width="33%" valign="top">
      <h3>🔒 No answer leaks</h3>
      Correct answers are <b>never sent</b> to the student before the result. One attempt per student per exam.
    </td>
    <td width="33%" valign="top">
      <h3>💾 Autosave</h3>
      Answers are saved every 30 seconds and when the student leaves, so a dropped connection does not lose work.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <h3>📊 Results & stats</h3>
      Per-student scores, plus average, highest and lowest for each exam.
    </td>
    <td valign="top">
      <h3>📤 Export</h3>
      Download results as <b>Excel</b> or <b>CSV</b>, protected against spreadsheet formula injection.
    </td>
    <td valign="top">
      <h3>🛡️ Three roles</h3>
      Admin, Teacher and Student, each with their own screens and server-side permissions.
    </td>
  </tr>
</table>

### 👥 What each role does

| Role | What they can do |
|------|------------------|
| 🛡️ **Admin** | Add, edit, deactivate and delete users. Assign the Student, Teacher or Admin role. |
| 👩‍🏫 **Teacher** | Create and edit draft exams, add multiple-choice and true/false questions, publish to chosen students, read results and export them. |
| 🎒 **Student** | See assigned exams and their state, take an exam with a live countdown, see the result right after submitting. |
| 🔐 **Everyone** | Log in by email and reset a forgotten password with a one-time code. |

All **14 use cases** from the analysis phase are implemented, in four groups: accounts, exam management, taking exams and results.

<details>
<summary><b>🧠 Rules the system enforces</b></summary>

- An exam can be edited only while it is a **draft**, and cannot be deleted once students have attempts.
- Publishing needs at least one question, at least one active student and an end time in the future.
- The deadline of an attempt is `min(start + duration, exam end time)`.
- If the student leaves or the timer ends, the server auto-submits with a 10 second grace.

</details>

---

## 🚀 Quick start

You need **Python 3.12+** and **Flutter**. Start the backend first, then the app.

<table>
<tr>
<td valign="top" width="50%">

**1 · Backend**

```
cd backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python manage.py migrate
python manage.py createsuperuser
python manage.py runserver
```

</td>
<td valign="top" width="50%">

**2 · App**

```
cd app
flutter pub get
flutter run
```

</td>
</tr>
</table>

- Log in by **email**. The superuser is the Admin. Create a Teacher and a Student from the Admin screen.
- Password-reset codes are printed in the `runserver` console, so no real email is sent.
- The Android emulator reaches the backend at `http://10.0.2.2:8000` (default). Chrome and desktop use `http://127.0.0.1:8000`. You can change the address from the ⚙️ icon on the login screen.
- Android needs the INTERNET permission and `usesCleartextTraffic="true"` in `AndroidManifest.xml` (already set).

### 🎬 Try the full flow

1. **Admin** creates a Teacher and a Student.
2. **Teacher** creates an exam, adds questions and publishes it to the student.
3. **Student** starts the exam, answers and submits (or lets the timer end).
4. **Teacher** opens **Results** and exports Excel or CSV.

---

## 🧭 How it works

### Architecture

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

### Taking an exam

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

### Lifecycle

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

## 🔌 API

Base path `/api/`. Authentication uses a token: `Authorization: Token <key>`.

<details>
<summary><b>All endpoints</b></summary>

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

## 🧱 Project structure

```
exam_platform/
├── backend/               Django REST API
│   ├── config/            settings, urls
│   ├── accounts/          users, roles, auth, password reset
│   └── exams/             exams, questions, attempts, results, export
├── app/                   Flutter app
│   └── lib/
│       ├── api.dart       HTTP client
│       ├── session.dart   login state (Provider)
│       ├── theme.dart     Material 3 theme
│       └── screens/       admin, teacher and student screens
└── docs/                  README assets
```

---

## 📝 Notes

- Development settings only (`DEBUG = True`, `ALLOWED_HOSTS = ["*"]`, the default Django `SECRET_KEY`). Not for production.
- Built for the Software Engineering course (SAD301) at Benha National University.
