String _two(int n) => n.toString().padLeft(2, '0');

String formatDateTime(DateTime value) {
  final d = value.toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
}

DateTime parseTime(dynamic value) => DateTime.parse(value as String).toLocal();

class Exam {
  Exam.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        title = json['title'] as String,
        subject = json['subject'] as String,
        duration = json['duration'] as int,
        start = parseTime(json['start_time']),
        end = parseTime(json['end_time']),
        status = json['status'] as String,
        questionCount = (json['question_count'] as int?) ?? 0,
        studentCount = (json['student_count'] as int?) ?? 0;

  final int id;
  final String title;
  final String subject;
  final int duration;
  final DateTime start;
  final DateTime end;
  final String status;
  final int questionCount;
  final int studentCount;

  bool get isDraft => status == 'draft';
}

class Question {
  Question.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        text = json['text'] as String,
        type = json['type'] as String,
        choices = List<String>.from(json['choices'] as List),
        correctAnswer = json['correct_answer'] as String,
        mark = json['mark'] as int;

  final int id;
  final String text;
  final String type;
  final List<String> choices;
  final String correctAnswer;
  final int mark;
}

String formatNumber(num n) => n == n.roundToDouble() ? n.toInt().toString() : n.toString();

class StudentExam {
  StudentExam.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        title = json['title'] as String,
        subject = json['subject'] as String,
        duration = json['duration'] as int,
        start = parseTime(json['start_time']),
        end = parseTime(json['end_time']),
        questionCount = json['question_count'] as int,
        state = json['state'] as String,
        attemptId = json['attempt_id'] as int?;

  final int id;
  final String title;
  final String subject;
  final int duration;
  final DateTime start;
  final DateTime end;
  final int questionCount;
  final String state; // open, upcoming, closed, in_progress, submitted
  final int? attemptId;
}