import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class ProfCourseItem {
  final int id;
  final String courseName;
  final String semesterId;

  ProfCourseItem({
    required this.id,
    required this.courseName,
    required this.semesterId,
  });

  factory ProfCourseItem.fromJson(dynamic json) {
    return ProfCourseItem(
      id: int.tryParse(json['id']?.toString() ??
              json['course_id']?.toString() ??
              '0') ??
          0,
      courseName: json['course_name']?.toString() ??
          json['name']?.toString() ??
          'Course',
      semesterId: json['semester_id']?.toString() ?? '-',
    );
  }
}

class ProfQuizItem {
  final int id;
  final int courseId;
  final String quizTitle;
  final String courseName;
  final String status;
  final int totalQuestions;
  final int timeLimit;
  final String quizLink;

  ProfQuizItem({
    required this.id,
    required this.courseId,
    required this.quizTitle,
    required this.courseName,
    required this.status,
    required this.totalQuestions,
    required this.timeLimit,
    required this.quizLink,
  });

  factory ProfQuizItem.fromJson(dynamic json) {
    return ProfQuizItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      courseId: int.tryParse(json['course_id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Untitled Quiz',
      courseName: json['course_name']?.toString() ?? 'Course',
      status: (json['quiz_status'] ?? json['status'] ?? 'draft').toString(),
      totalQuestions: int.tryParse(json['total_questions']?.toString() ??
              json['question_count']?.toString() ??
              '0') ??
          0,
      timeLimit: int.tryParse(json['time_limit']?.toString() ?? '15') ?? 15,
      quizLink: json['quiz_link']?.toString() ?? '',
    );
  }
}

class ProfDivisionItem {
  final int id;
  final String divisionName;

  ProfDivisionItem({
    required this.id,
    required this.divisionName,
  });

  factory ProfDivisionItem.fromJson(dynamic json) {
    return ProfDivisionItem(
      id: int.tryParse(json['id']?.toString() ??
              json['division_id']?.toString() ??
              '0') ??
          0,
      divisionName: json['division']?.toString() ??
          json['division_name']?.toString() ??
          'Division',
    );
  }
}

class ProfStudentSubmission {
  final String studentName;
  final String enrollmentNo;
  final num score;
  final num totalMarks;
  final String status;
  final bool isPublished;

  ProfStudentSubmission({
    required this.studentName,
    required this.enrollmentNo,
    required this.score,
    required this.totalMarks,
    required this.status,
    required this.isPublished,
  });

  factory ProfStudentSubmission.fromJson(dynamic json) {
    return ProfStudentSubmission(
      studentName: json['student_name']?.toString() ??
          json['user_name']?.toString() ??
          json['name']?.toString() ??
          'Student',
      enrollmentNo: json['enrollment_no']?.toString() ??
          json['email']?.toString() ??
          '-',
      score: num.tryParse(json['total_score']?.toString() ??
              json['score']?.toString() ??
              '0') ??
          0,
      totalMarks: num.tryParse(json['total_marks']?.toString() ?? '0') ?? 0,
      status: json['attempt_status']?.toString() ??
          json['status']?.toString() ??
          'Completed',
      isPublished: json['is_published'] == true || json['is_published'] == 1,
    );
  }
}

class ProfOverviewResponse {
  final List<ProfCourseItem> courses;
  final List<ProfQuizItem> quizzes;
  final String? error;

  ProfOverviewResponse({
    required this.courses,
    required this.quizzes,
    this.error,
  });
}

class ProfSubmissionsResponse {
  final List<ProfStudentSubmission> submissions;
  final String? error;

  ProfSubmissionsResponse({
    required this.submissions,
    this.error,
  });
}

class ProfActionResponse {
  final bool success;
  final String message;

  ProfActionResponse({
    required this.success,
    required this.message,
  });
}

class ProfessorService {
  final _authService = AuthService();

  Future<ProfOverviewResponse> fetchOverview() async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = {
        'Content-Type': 'application/json',
        if (cookie != null) 'Cookie': cookie,
      };

      final responses = await Future.wait([
        http
            .get(Uri.parse(ApiConfig.profAssignedMappingsUrl), headers: headers)
            .timeout(const Duration(seconds: 45)),
        http
            .get(Uri.parse(ApiConfig.profQuizzesUrl), headers: headers)
            .timeout(const Duration(seconds: 45)),
      ]);

      List<ProfCourseItem> courses = [];
      if (responses[0].statusCode == 200) {
        final mapData = jsonDecode(responses[0].body);
        final rawCourses = mapData['assigned_courses'] as List? ?? [];
        courses = rawCourses.map((c) => ProfCourseItem.fromJson(c)).toList();
      }

      List<ProfQuizItem> quizzes = [];
      if (responses[1].statusCode == 200) {
        final quizData = jsonDecode(responses[1].body);
        final rawQuizzes = quizData is List
            ? quizData
            : (quizData['quizzes'] as List? ?? []);
        quizzes = rawQuizzes.map((q) => ProfQuizItem.fromJson(q)).toList();
      } else {
        return ProfOverviewResponse(
          courses: courses,
          quizzes: [],
          error: 'Could not load quizzes (${responses[1].statusCode}).',
        );
      }

      return ProfOverviewResponse(courses: courses, quizzes: quizzes);
    } catch (e) {
      return ProfOverviewResponse(
        courses: [],
        quizzes: [],
        error: 'Unable to reach server. Pull down to retry.',
      );
    }
  }

  Future<ProfActionResponse> generateQuiz({
    required int courseId,
    required int numQuestions,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .post(
            Uri.parse(ApiConfig.profGenerateQuizUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
            body: jsonEncode({
              'course_id': courseId,
              'num_questions': numQuestions,
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 201 || response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Quiz generated successfully!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Quiz generation failed.',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while generating quiz.',
      );
    }
  }

  Future<List<ProfDivisionItem>> fetchDivisions(int courseId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profDivisionsUrl}?course_id=$courseId'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List ? data : (data['divisions'] as List? ?? []);
        return list.map((d) => ProfDivisionItem.fromJson(d)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<ProfActionResponse> publishQuiz({
    required int quizId,
    required int timeLimit,
    required List<int> divisionIds,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .post(
            Uri.parse('${ApiConfig.profQuizzesUrl}/$quizId/publish'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
            body: jsonEncode({
              'quiz_id': quizId,
              'time_limit': timeLimit,
              'division_ids': divisionIds,
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Quiz published to students!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Failed to publish quiz.',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while publishing quiz.',
      );
    }
  }

  Future<ProfActionResponse> deleteQuiz(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .delete(
            Uri.parse('${ApiConfig.profQuizzesUrl}/$quizId'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Quiz deleted.',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Could not delete quiz.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while deleting quiz.',
      );
    }
  }

  Future<ProfSubmissionsResponse> fetchQuizSubmissions(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profQuizResultsUrl}/$quizId'),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List
            ? data
            : (data['results'] as List? ??
                data['submissions'] as List? ??
                []);
        return ProfSubmissionsResponse(
          submissions:
              list.map((s) => ProfStudentSubmission.fromJson(s)).toList(),
        );
      }
      return ProfSubmissionsResponse(
        submissions: [],
        error: 'Unable to load submissions (${response.statusCode}).',
      );
    } catch (_) {
      return ProfSubmissionsResponse(
        submissions: [],
        error: 'Network error loading student submissions.',
      );
    }
  }

  Future<ProfActionResponse> publishQuizResults(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final response = await http
          .post(
            Uri.parse(ApiConfig.profPublishResultsUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
            body: jsonEncode({'quiz_id': quizId}),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message:
              data['message']?.toString() ?? 'Results published to students!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Failed to publish results.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while publishing results.',
      );
    }
  }
}