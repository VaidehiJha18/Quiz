import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class StudentQuizItem {
  final int id;
  final String quizTitle;
  final String course;
  final String teacher;
  final int totalQuestions;
  final int timeLimit;
  final String quizToken;
  final String computedStatus;
  final String? startTime;
  final String? endTime;

  StudentQuizItem({
    required this.id,
    required this.quizTitle,
    required this.course,
    required this.teacher,
    required this.totalQuestions,
    required this.timeLimit,
    required this.quizToken,
    required this.computedStatus,
    this.startTime,
    this.endTime,
  });

  factory StudentQuizItem.fromJson(dynamic json) {
    return StudentQuizItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Untitled Quiz',
      course: json['course']?.toString() ?? 'General Course',
      teacher: json['teacher']?.toString() ?? 'Professor',
      totalQuestions: int.tryParse(json['total_questions']?.toString() ?? '0') ?? 0,
      timeLimit: int.tryParse(json['time_limit']?.toString() ?? '15') ?? 15,
      quizToken: json['quiz_token']?.toString() ?? '',
      computedStatus: json['computed_status']?.toString() ?? 'available',
      startTime: json['start_time']?.toString(),
      endTime: json['end_time']?.toString(),
    );
  }
}

class DashboardQuizzesResponse {
  final List<StudentQuizItem> quizzes;
  final String? error;

  DashboardQuizzesResponse({required this.quizzes, this.error});
}

class QuizHistoryItem {
  final int? attemptId;
  final int quizId;
  final String quizTitle;
  final String course;
  final String teacher;
  final int totalQuestions;
  final num totalScore;
  final String? submitTime;
  final bool isPublished;
  final String status;

  QuizHistoryItem({
    this.attemptId,
    required this.quizId,
    required this.quizTitle,
    required this.course,
    required this.teacher,
    required this.totalQuestions,
    required this.totalScore,
    this.submitTime,
    required this.isPublished,
    required this.status,
  });

  factory QuizHistoryItem.fromJson(dynamic json) {
    return QuizHistoryItem(
      attemptId: json['attempt_id'] != null
          ? int.tryParse(json['attempt_id'].toString())
          : null,
      quizId: int.tryParse(json['quiz_id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Untitled Quiz',
      course: json['course']?.toString() ?? 'General Course',
      teacher: json['teacher']?.toString() ?? 'N/A',
      totalQuestions: int.tryParse(json['total_questions']?.toString() ?? '0') ?? 0,
      totalScore: num.tryParse(json['total_score']?.toString() ?? '0') ?? 0,
      submitTime: json['submit_time']?.toString(),
      isPublished: json['is_published'] == true || json['is_published'] == 1,
      status: json['status']?.toString() ??
          json['attempt_status']?.toString() ??
          'Completed',
    );
  }
}

class QuizHistoryResponse {
  final List<QuizHistoryItem> items;
  final String? error;

  QuizHistoryResponse({required this.items, this.error});
}

class OptionReviewItem {
  final int id;
  final String text;
  final String status;

  OptionReviewItem({
    required this.id,
    required this.text,
    required this.status,
  });

  factory OptionReviewItem.fromJson(dynamic json) {
    return OptionReviewItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      text: json['text']?.toString() ?? '',
      status: json['status']?.toString() ?? 'neutral',
    );
  }
}

class QuestionReviewItem {
  final String questionTxt;
  final num marks;
  final num marksAwarded;
  final String? unit;
  final String? unitTitle;
  final List<OptionReviewItem> options;

  QuestionReviewItem({
    required this.questionTxt,
    required this.marks,
    required this.marksAwarded,
    this.unit,
    this.unitTitle,
    required this.options,
  });

  factory QuestionReviewItem.fromJson(dynamic json) {
    final rawOpts = json['options'] as List? ?? [];
    final parsedOpts = rawOpts.map((o) => OptionReviewItem.fromJson(o)).toList();
    return QuestionReviewItem(
      questionTxt: json['question_txt']?.toString() ?? '',
      marks: num.tryParse(json['marks']?.toString() ?? '1') ?? 1,
      marksAwarded: num.tryParse(json['marks_awarded']?.toString() ?? '0') ?? 0,
      unit: json['unit']?.toString(),
      unitTitle: json['unit_title']?.toString(),
      options: parsedOpts,
    );
  }
}

class WeakAreaItem {
  final String unit;
  final String unitTitle;
  final num accuracy;
  final String? topics;

  WeakAreaItem({
    required this.unit,
    required this.unitTitle,
    required this.accuracy,
    this.topics,
  });

  factory WeakAreaItem.fromJson(dynamic json) {
    return WeakAreaItem(
      unit: json['unit']?.toString() ?? '',
      unitTitle: json['unit_title']?.toString() ?? 'Topic',
      accuracy: num.tryParse(json['accuracy']?.toString() ?? '0') ?? 0,
      topics: json['unit_topics']?.toString() ?? json['topics']?.toString(),
    );
  }
}

class AttemptResultDetail {
  final String quizTitle;
  final num totalScore;
  final int totalQuestions;
  final String? submitTime;
  final List<QuestionReviewItem> questions;
  final List<WeakAreaItem> weakAreas;

  AttemptResultDetail({
    required this.quizTitle,
    required this.totalScore,
    required this.totalQuestions,
    this.submitTime,
    required this.questions,
    required this.weakAreas,
  });

  factory AttemptResultDetail.fromJson(dynamic json) {
    final meta = json['meta'] ?? {};
    final rawQs = json['questions'] as List? ?? [];
    final rawWeak = json['weak_areas'] as List? ?? [];

    return AttemptResultDetail(
      quizTitle: meta['quiz_title']?.toString() ?? 'Quiz Result',
      totalScore: num.tryParse(meta['total_score']?.toString() ?? '0') ?? 0,
      totalQuestions: int.tryParse(meta['total_questions']?.toString() ?? '0') ?? 0,
      submitTime: meta['submit_time']?.toString(),
      questions: rawQs.map((q) => QuestionReviewItem.fromJson(q)).toList(),
      weakAreas: rawWeak.map((w) => WeakAreaItem.fromJson(w)).toList(),
    );
  }
}

class AttemptResultResponse {
  final AttemptResultDetail? detail;
  final String? error;

  AttemptResultResponse({this.detail, this.error});
}

class StudentService {
  final _authService = AuthService();

  Future<DashboardQuizzesResponse> fetchDashboardQuizzes() async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse(ApiConfig.studentDashboardUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        final quizzes = list.map((item) => StudentQuizItem.fromJson(item)).toList();
        return DashboardQuizzesResponse(quizzes: quizzes);
      } else {
        return DashboardQuizzesResponse(
          quizzes: [],
          error: 'Could not load quizzes (${response.statusCode}).',
        );
      }
    } catch (e) {
      return DashboardQuizzesResponse(
        quizzes: [],
        error: 'Unable to reach server. Pull down to retry.',
      );
    }
  }

  Future<QuizHistoryResponse> fetchQuizHistory() async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse(ApiConfig.studentHistoryUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        final items = list.map((item) => QuizHistoryItem.fromJson(item)).toList();
        return QuizHistoryResponse(items: items);
      } else {
        return QuizHistoryResponse(
          items: [],
          error: 'Could not load history (${response.statusCode}).',
        );
      }
    } catch (e) {
      return QuizHistoryResponse(
        items: [],
        error: 'Unable to reach server. Pull down to retry.',
      );
    }
  }

  Future<AttemptResultResponse> fetchAttemptResult(int attemptId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse('${ApiConfig.studentResultUrl}/$attemptId'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return AttemptResultResponse(detail: AttemptResultDetail.fromJson(data));
      } else {
        return AttemptResultResponse(
          error: data['message']?.toString() ?? 'Result not available yet.',
        );
      }
    } catch (e) {
      return AttemptResultResponse(
        error: 'Unable to load result details.',
      );
    }
  }
}