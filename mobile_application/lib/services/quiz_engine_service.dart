import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class TakeQuizOption {
  final int id;
  final String text;

  TakeQuizOption({
    required this.id,
    required this.text,
  });

  factory TakeQuizOption.fromJson(dynamic json) {
    return TakeQuizOption(
      id: int.tryParse(json['id']?.toString() ??
              json['option_id']?.toString() ??
              '0') ??
          0,
      text: json['option_txt']?.toString() ??
          json['text']?.toString() ??
          json['option_text']?.toString() ??
          '',
    );
  }
}

class TakeQuizQuestion {
  final int id;
  final String questionTxt;
  final num marks;
  final List<TakeQuizOption> options;

  TakeQuizQuestion({
    required this.id,
    required this.questionTxt,
    required this.marks,
    required this.options,
  });

  factory TakeQuizQuestion.fromJson(dynamic json) {
    final rawOpts = json['options'] as List? ?? [];
    return TakeQuizQuestion(
      id: int.tryParse(json['id']?.toString() ??
              json['question_id']?.toString() ??
              '0') ??
          0,
      questionTxt: json['question_txt']?.toString() ??
          json['question']?.toString() ??
          json['text']?.toString() ??
          '',
      marks: num.tryParse(json['marks']?.toString() ?? '1') ?? 1,
      options: rawOpts.map((o) => TakeQuizOption.fromJson(o)).toList(),
    );
  }
}

class QuizSessionData {
  final int attemptId;
  final int quizId;
  final String quizTitle;
  final int timeLimitMinutes;
  final List<TakeQuizQuestion> questions;

  QuizSessionData({
    required this.attemptId,
    required this.quizId,
    required this.quizTitle,
    required this.timeLimitMinutes,
    required this.questions,
  });

  factory QuizSessionData.fromJson(dynamic json, int fallbackTimeLimit) {
    final quizMeta = json['quiz'] ?? json;
    final rawQs = json['questions'] as List? ?? [];

    return QuizSessionData(
      attemptId: int.tryParse(json['attempt_id']?.toString() ?? '0') ?? 0,
      quizId: int.tryParse(quizMeta['id']?.toString() ??
              json['quiz_id']?.toString() ??
              '0') ??
          0,
      quizTitle: quizMeta['quiz_title']?.toString() ??
          quizMeta['title']?.toString() ??
          'Active Quiz',
      timeLimitMinutes: int.tryParse(quizMeta['time_limit']?.toString() ??
              json['time_limit']?.toString() ??
              '$fallbackTimeLimit') ??
          fallbackTimeLimit,
      questions: rawQs.map((q) => TakeQuizQuestion.fromJson(q)).toList(),
    );
  }
}

class StartQuizResponse {
  final QuizSessionData? session;
  final String? error;

  StartQuizResponse({this.session, this.error});
}

class SubmitQuizResponse {
  final bool success;
  final String message;
  final int? attemptId;
  final bool isPublished;

  SubmitQuizResponse({
    required this.success,
    required this.message,
    this.attemptId,
    this.isPublished = false,
  });
}

class QuizEngineService {
  final _authService = AuthService();

  Future<StartQuizResponse> startQuiz(
    String quizToken,
    int fallbackTimeLimit,
  ) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse('${ApiConfig.takeQuizUrl}/$quizToken'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        final session = QuizSessionData.fromJson(data, fallbackTimeLimit);
        if (session.questions.isEmpty) {
          return StartQuizResponse(
            error: 'No questions were returned for this quiz.',
          );
        }
        return StartQuizResponse(session: session);
      } else {
        return StartQuizResponse(
          error: data['message']?.toString() ??
              'Unable to start quiz (${response.statusCode}).',
        );
      }
    } catch (e) {
      return StartQuizResponse(
        error: 'Could not connect to quiz server. Check your internet and retry.',
      );
    }
  }

  Future<bool> logViolation({
    required int attemptId,
    required String quizToken,
    required String violationType,
    required int count,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .post(
            Uri.parse(ApiConfig.violationUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
            body: jsonEncode({
              'attempt_id': attemptId,
              'quiz_token': quizToken,
              'violation_type': violationType,
              'type': violationType,
              'count': count,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['force_submit'] == true || data['terminated'] == true) {
          return true;
        }
      }
    } catch (_) {
      // Never block the student UI if telemetry ping fails offline
    }
    return false;
  }

  Future<SubmitQuizResponse> submitQuiz({
    required int attemptId,
    required String quizToken,
    required dynamic answers,
    required bool isAutoSubmit,
    required int violationsCount,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .post(
            Uri.parse(ApiConfig.submitQuizUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
            body: jsonEncode({
              'attempt_id': attemptId,
              'quiz_token': quizToken,
              'answers': answers,
              'is_auto_submit': isAutoSubmit,
              'violations': violationsCount,
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return SubmitQuizResponse(
          success: true,
          message: data['message']?.toString() ?? 'Quiz submitted successfully!',
          attemptId: int.tryParse(data['attempt_id']?.toString() ?? '$attemptId'),
          isPublished: data['is_published'] == true || data['is_published'] == 1,
        );
      } else {
        return SubmitQuizResponse(
          success: false,
          message: data['message']?.toString() ?? 'Submission failed.',
        );
      }
    } catch (e) {
      return SubmitQuizResponse(
        success: false,
        message: 'Network error while submitting. Tap Submit again.',
      );
    }
  }
}