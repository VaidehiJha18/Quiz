
typedef JsonMap = Map<String, dynamic>;

DateTime? _parseScheduleDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final text = raw.toString().trim();
  if (text.isEmpty) return null;
  final normalized = text.contains('T') ? text : text.replaceFirst(' ', 'T');
  return DateTime.tryParse(normalized);
}

class StudentProfile {
  final String id;
  final String name;
  final String enrollmentNo;
  final String email;
  final String division;

  StudentProfile({
    required this.id,
    required this.name,
    required this.enrollmentNo,
    required this.email,
    required this.division,
  });

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final first = (json['f_name'] ?? '').toString().trim();
    final last = (json['l_name'] ?? '').toString().trim();
    final fullName =
        (json['user_name'] ?? json['username'] ?? json['name'] ?? '$first $last')
            .toString()
            .trim();
    final resolvedId =
        (json['id'] ?? json['user_id'] ?? json['student_id'] ?? '').toString();
    final rawEnrollment =
        (json['enrollment_no'] ?? json['enrollmentNo'] ?? '').toString().trim();

    return StudentProfile(
      id: resolvedId,
      name: fullName.isEmpty ? 'Student' : fullName,
      enrollmentNo: rawEnrollment.isNotEmpty
          ? rawEnrollment
          : (resolvedId.isNotEmpty ? resolvedId : 'N/A'),
      email: (json['email'] ?? '').toString(),
      division: (json['division'] ?? json['div'] ?? '').toString(),
    );
  }
}

class StudentKpis {
  final int activeQuizzes;
  final int completed;
  final int missed;
  final int publishedResults;

  StudentKpis({
    required this.activeQuizzes,
    required this.completed,
    required this.missed,
    required this.publishedResults,
  });
}

class AvailableQuizItem {
  final String id;
  final String token;
  final String title;
  final String course;
  final String professorName;
  final int questionCount;
  final int durationMinutes;
  final String windowText;
  final String dueDateText;
  final String status;
  final DateTime? startTime;
  final DateTime? endTime;

  AvailableQuizItem({
    required this.id,
    required this.token,
    required this.title,
    required this.course,
    required this.professorName,
    required this.questionCount,
    required this.durationMinutes,
    required this.windowText,
    required this.dueDateText,
    required this.status,
    this.startTime,
    this.endTime,
  });

  factory AvailableQuizItem.fromJson(Map<String, dynamic> json) {
    final startStr = json['start_time']?.toString() ?? '';
    final endStr = json['end_time']?.toString() ?? '';
    final parsedStart = _parseScheduleDate(json['start_time']);
    final parsedEnd = _parseScheduleDate(json['end_time']);
    final window = (startStr.isNotEmpty || endStr.isNotEmpty)
        ? '$startStr → $endStr'
        : 'Live Window';

    return AvailableQuizItem(
      id: (json['id'] ?? json['quiz_id'] ?? '').toString(),
      token: (json['quiz_token'] ?? json['token'] ?? '').toString(),
      title: (json['quiz_title'] ?? json['title'] ?? 'Untitled Quiz').toString(),
      course: (json['course'] ?? 'General').toString(),
      professorName:
          (json['teacher'] ?? json['professor_name'] ?? 'Professor').toString(),
      questionCount:
          int.tryParse((json['total_questions'] ?? 10).toString()) ?? 10,
      durationMinutes:
          int.tryParse((json['time_limit'] ?? 10).toString()) ?? 10,
      windowText: window,
      dueDateText: endStr.isNotEmpty ? endStr : 'Open',
      status: (json['computed_status'] ?? json['status'] ?? 'available')
          .toString()
          .toLowerCase(),
      startTime: parsedStart,
      endTime: parsedEnd,
    );
  }
}

class QuizOption {
  final String id;
  final String text;

  QuizOption({
    required this.id,
    required this.text,
  });

  factory QuizOption.fromJson(Map<String, dynamic> json) {
    return QuizOption(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? json['option_text'] ?? '').toString(),
    );
  }
}

class QuizQuestion {
  final String id;
  final String text;
  final int marks;
  final List<QuizOption> options;

  QuizQuestion({
    required this.id,
    required this.text,
    required this.marks,
    required this.options,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOpts = (json['options'] as List? ?? []);
    return QuizQuestion(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? json['question_txt'] ?? '').toString(),
      marks: int.tryParse((json['marks'] ?? 1).toString()) ?? 1,
      options: rawOpts
          .map((e) => QuizOption.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class QuizSessionPayload {
  final String token;
  final String title;
  final int durationSeconds;
  final int maxViolations;
  final List<QuizQuestion> questions;

  QuizSessionPayload({
    required this.token,
    required this.title,
    required this.durationSeconds,
    required this.maxViolations,
    required this.questions,
  });
}

class StudentHistoryItem {
  final String attemptId;
  final String quizId;
  final String title;
  final String course;
  final String professorName;
  final String status;
  final double? score;
  final double? totalMarks;
  final bool isPublished;
  final String submittedAt;

  StudentHistoryItem({
    required this.attemptId,
    required this.quizId,
    required this.title,
    required this.course,
    required this.professorName,
    required this.status,
    this.score,
    this.totalMarks,
    required this.isPublished,
    required this.submittedAt,
  });

  factory StudentHistoryItem.fromJson(Map<String, dynamic> json) {
    return StudentHistoryItem(
      attemptId: json['attempt_id']?.toString() ?? '',
      quizId: (json['quiz_id'] ?? '').toString(),
      title: (json['quiz_title'] ?? 'Quiz').toString(),
      course: (json['course'] ?? 'Course').toString(),
      professorName: (json['teacher'] ?? 'N/A').toString(),
      status: (json['status'] ?? json['attempt_status'] ?? 'pending')
          .toString()
          .toLowerCase(),
      score: json['total_score'] != null
          ? double.tryParse(json['total_score'].toString())
          : null,
      totalMarks: json['total_marks'] != null
          ? double.tryParse(json['total_marks'].toString())
          : null,
      isPublished: json['is_published'] == true || json['is_published'] == 1,
      submittedAt: (json['submit_time'] ?? '').toString(),
    );
  }
}