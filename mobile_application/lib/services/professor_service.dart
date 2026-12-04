import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class ProfCourseMapping {
  final int courseId;
  final String courseName;
  final String schoolName;
  final String programName;
  final String departmentName;
  final String semesterName;

  ProfCourseMapping({
    required this.courseId,
    required this.courseName,
    required this.schoolName,
    required this.programName,
    required this.departmentName,
    required this.semesterName,
  });

  factory ProfCourseMapping.fromJson(dynamic json) {
    final semRaw = json['semester_name']?.toString() ??
        json['semester']?.toString() ??
        json['semester_id']?.toString() ??
        'Semester 4';
    final semFormatted =
        semRaw.toLowerCase().contains('sem') ? semRaw : 'Semester $semRaw';

    return ProfCourseMapping(
      courseId: int.tryParse(json['course_id']?.toString() ??
              json['id']?.toString() ??
              '0') ??
          0,
      courseName: json['course_name']?.toString() ??
          json['name']?.toString() ??
          'Course',
      schoolName: json['school_name']?.toString() ??
          json['school']?.toString() ??
          'School of Technology',
      programName: json['program_name']?.toString() ??
          json['program']?.toString() ??
          'Bachelors of Technology',
      departmentName: json['department_name']?.toString() ??
          json['department']?.toString() ??
          'Computer Science & Engineering',
      semesterName: semFormatted,
    );
  }
}

class ProfQuizItem {
  final int id;
  final int courseId;
  final String quizTitle;
  final String schoolName;
  final String departmentName;
  final String semesterName;
  final String courseName;
  final String divisionName;
  final int totalQuestions;
  final int timeLimit;
  final String status;
  final String startTime;
  final String endTime;
  final String generatedOn;
  final String quizToken;
  final int attemptCount;

  ProfQuizItem({
    required this.id,
    required this.courseId,
    required this.quizTitle,
    required this.schoolName,
    required this.departmentName,
    required this.semesterName,
    required this.courseName,
    required this.divisionName,
    required this.totalQuestions,
    required this.timeLimit,
    required this.status,
    required this.startTime,
    required this.endTime,
    required this.generatedOn,
    required this.quizToken,
    required this.attemptCount,
  });

  bool get isPublished => status.toLowerCase() == 'published';

  factory ProfQuizItem.fromJson(dynamic json) {
    final div = json['division']?.toString() ??
        json['division_name']?.toString() ??
        '';
    final rawLink = json['quiz_link']?.toString() ?? '';
    String extractedToken = json['token']?.toString() ??
        json['quiz_token']?.toString() ??
        '';
    if (extractedToken.isEmpty && rawLink.contains('/')) {
      extractedToken = rawLink.split('/').where((s) => s.isNotEmpty).last;
    }

    final rawCourse = json['course'];
    final resolvedCourseName = json['course_name']?.toString() ??
        (rawCourse is Map
            ? rawCourse['course_name']?.toString()
            : rawCourse?.toString()) ??
        'Database Management System';

    return ProfQuizItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      courseId: int.tryParse(json['course_id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Untitled Quiz',
      schoolName: json['school_name']?.toString() ?? 'School of Technology',
      departmentName: json['department_name']?.toString() ??
          'Computer Science & Engineering',
      semesterName: json['semester_name']?.toString() ??
          (json['semester_id'] != null
              ? 'Semester ${json['semester_id']}'
              : 'Semester 4'),
      courseName: resolvedCourseName,
      divisionName: div.isEmpty || div == 'null' ? 'Not Assigned' : div,
      totalQuestions: int.tryParse(json['total_questions']?.toString() ??
              json['question_count']?.toString() ??
              '10') ??
          10,
      timeLimit: int.tryParse(json['time_limit']?.toString() ?? '15') ?? 15,
      status: (json['quiz_status'] ?? json['status'] ?? 'Active').toString(),
      startTime: json['start_time']?.toString() ?? '',
      endTime: json['end_time']?.toString() ?? '',
      generatedOn: json['created_at']?.toString() ??
          json['generated_on']?.toString() ??
          '-',
      quizToken: extractedToken,
      attemptCount: int.tryParse(json['attempt_count']?.toString() ??
              json['attempts']?.toString() ??
              '0') ??
          0,
    );
  }
}

class ProfDivisionItem {
  final int id;
  final String divisionName;

  ProfDivisionItem({required this.id, required this.divisionName});

  factory ProfDivisionItem.fromJson(dynamic json) {
    if (json is String) {
      return ProfDivisionItem(id: 0, divisionName: json);
    }
    final parsedId = int.tryParse(
          json['id']?.toString() ??
              json['division_id']?.toString() ??
              json['div_id']?.toString() ??
              '0',
        ) ??
        0;
    final parsedName = json['division']?.toString() ??
        json['division_name']?.toString() ??
        json['div_name']?.toString() ??
        json['name']?.toString() ??
        'Division';
    return ProfDivisionItem(
      id: parsedId,
      divisionName: parsedName,
    );
  }
}

class ProfQuestionItem {
  final int id;
  final int courseId;
  final String courseName;
  final int unit;
  final String questionType;
  final String questionText;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;
  final String correctOption;

  ProfQuestionItem({
    required this.id,
    required this.courseId,
    required this.courseName,
    required this.unit,
    required this.questionType,
    required this.questionText,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
    required this.correctOption,
  });

  factory ProfQuestionItem.fromJson(dynamic json) {
    final opts = json['options'] as List?;
    String a = json['option_a']?.toString() ?? '';
    String b = json['option_b']?.toString() ?? '';
    String c = json['option_c']?.toString() ?? '';
    String d = json['option_d']?.toString() ?? '';
    String correct = (json['correct_option']?.toString() ?? 'A').toUpperCase();

    if (opts != null && opts.isNotEmpty) {
      if (opts.isNotEmpty) a = opts[0]['option_txt']?.toString() ?? a;
      if (opts.length > 1) b = opts[1]['option_txt']?.toString() ?? b;
      if (opts.length > 2) c = opts[2]['option_txt']?.toString() ?? c;
      if (opts.length > 3) d = opts[3]['option_txt']?.toString() ?? d;
      for (int i = 0; i < opts.length; i++) {
        if (opts[i]['is_correct'] == true || opts[i]['is_correct'] == 1) {
          correct = ['A', 'B', 'C', 'D'][i];
        }
      }
    }

    return ProfQuestionItem(
      id: int.tryParse(json['id']?.toString() ??
              json['question_id']?.toString() ??
              '0') ??
          0,
      courseId: int.tryParse(json['course_id']?.toString() ?? '0') ?? 0,
      courseName: json['course_name']?.toString() ?? '',
      unit: int.tryParse(json['unit']?.toString() ?? '1') ?? 1,
      questionType: (json['question_type'] ?? json['type'] ?? 'MCQ')
          .toString()
          .toUpperCase(),
      questionText: json['question_txt']?.toString() ??
          json['question_text']?.toString() ??
          '',
      optionA: a,
      optionB: b,
      optionC: c,
      optionD: d,
      correctOption: correct,
    );
  }
}

class ProfStudentSubmission {
  final int attemptId;
  final String studentName;
  final String enrollmentNo;
  final num score;
  final num totalMarks;
  final int violations;
  final String status;
  final bool isPublished;

  ProfStudentSubmission({
    required this.attemptId,
    required this.studentName,
    required this.enrollmentNo,
    required this.score,
    required this.totalMarks,
    required this.violations,
    required this.status,
    required this.isPublished,
  });

  factory ProfStudentSubmission.fromJson(dynamic json) {
    return ProfStudentSubmission(
      attemptId: int.tryParse(json['attempt_id']?.toString() ?? '0') ?? 0,
      studentName: json['name']?.toString() ??
          json['student_name']?.toString() ??
          json['user_name']?.toString() ??
          'Student',
      enrollmentNo: json['enrollment_no']?.toString() ??
          json['email']?.toString() ??
          '-',
      score: num.tryParse(json['final_score']?.toString() ??
              json['total_score']?.toString() ??
              json['score']?.toString() ??
              '0') ??
          0,
      totalMarks: num.tryParse(json['total_marks']?.toString() ?? '10') ?? 10,
      violations: int.tryParse(json['violation_count']?.toString() ??
              json['violations']?.toString() ??
              '0') ??
          0,
      status: json['attempt_status']?.toString() ??
          json['status']?.toString() ??
          'Submitted',
      isPublished: json['is_published'] == true || json['is_published'] == 1,
    );
  }
}

class ProfPendingStudent {
  final String studentName;
  final String enrollmentNo;
  final String email;

  ProfPendingStudent({
    required this.studentName,
    required this.enrollmentNo,
    required this.email,
  });

  factory ProfPendingStudent.fromJson(dynamic json) {
    return ProfPendingStudent(
      studentName: json['name']?.toString() ?? 'Student',
      enrollmentNo: json['enrollment_no']?.toString() ?? '-',
      email: json['email']?.toString() ?? '-',
    );
  }
}

class ProfOverviewData {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> quizzes;
  final List<ProfQuestionItem> bankQuestions;
  final int totalAttemptsCount;
  final String? error;

  ProfOverviewData({
    required this.mappings,
    required this.quizzes,
    required this.bankQuestions,
    required this.totalAttemptsCount,
    this.error,
  });
}

class ProfActionResponse {
  final bool success;
  final String message;

  ProfActionResponse({required this.success, required this.message});
}

class ProfessorService {
  final _authService = AuthService();

  Map<String, String> _buildHeaders(String? cookie) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (cookie != null && cookie.isNotEmpty) {
      headers['Cookie'] = cookie;
    }
    return headers;
  }

  List<ProfQuestionItem> _parseQuestionList(dynamic decoded) {
    final list = decoded is List
        ? decoded
        : (decoded['questions'] as List? ??
            decoded['data'] as List? ??
            []);
    return list.map((q) => ProfQuestionItem.fromJson(q)).toList();
  }

  Future<ProfOverviewData> fetchDashboardData() async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);

      final responses = await Future.wait([
        http
            .get(Uri.parse(ApiConfig.profAssignedMappingsUrl), headers: headers)
            .timeout(const Duration(seconds: 45)),
        http
            .get(Uri.parse(ApiConfig.profQuizzesUrl), headers: headers)
            .timeout(const Duration(seconds: 45)),
        http
            .get(Uri.parse(ApiConfig.profQuestionsUrl), headers: headers)
            .timeout(const Duration(seconds: 45)),
      ]);

      List<ProfCourseMapping> mappings = [];
      if (responses[0].statusCode == 200) {
        final data = jsonDecode(responses[0].body);
        final list = data['assigned_courses'] as List? ?? [];
        mappings = list.map((m) => ProfCourseMapping.fromJson(m)).toList();
      }

      if (mappings.isEmpty) {
        final fallbackRes = await http
            .get(Uri.parse(ApiConfig.profMyCoursesUrl), headers: headers)
            .timeout(const Duration(seconds: 30));
        if (fallbackRes.statusCode == 200) {
          final list = jsonDecode(fallbackRes.body) as List? ?? [];
          mappings = list.map((m) => ProfCourseMapping.fromJson(m)).toList();
        }
      }

      List<ProfQuizItem> quizzes = [];
      if (responses[1].statusCode == 200) {
        final data = jsonDecode(responses[1].body);
        final list = data is List ? data : (data['quizzes'] as List? ?? []);
        quizzes = list.map((q) => ProfQuizItem.fromJson(q)).toList();
      }

      List<ProfQuestionItem> bankQuestions = [];
      if (responses[2].statusCode == 200) {
        bankQuestions = _parseQuestionList(jsonDecode(responses[2].body));
      }

      if (bankQuestions.isEmpty && mappings.isNotEmpty) {
        bankQuestions = await fetchCourseQuestions(mappings.first.courseId);
      }

      int totalAttempts = 0;
      for (final q in quizzes) {
        totalAttempts += q.attemptCount;
      }

      return ProfOverviewData(
        mappings: mappings,
        quizzes: quizzes,
        bankQuestions: bankQuestions,
        totalAttemptsCount: totalAttempts,
      );
    } catch (e) {
      return ProfOverviewData(
        mappings: [],
        quizzes: [],
        bankQuestions: [],
        totalAttemptsCount: 0,
        error: 'Unable to load professor dashboard. Pull down to refresh.',
      );
    }
  }

  Future<List<ProfQuestionItem>> fetchMyQuestions({int? courseId}) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final uri = courseId != null
          ? Uri.parse('${ApiConfig.profQuestionsUrl}?course_id=$courseId')
          : Uri.parse(ApiConfig.profQuestionsUrl);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final all = _parseQuestionList(jsonDecode(response.body));
        if (courseId != null) {
          return all
              .where((q) => q.courseId == 0 || q.courseId == courseId)
              .toList();
        }
        return all;
      }
    } catch (_) {}
    return [];
  }

  Future<List<ProfQuestionItem>> fetchCourseQuestions(int courseId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profQuestionsUrl}/by_course/$courseId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return _parseQuestionList(jsonDecode(response.body));
      }
    } catch (_) {}
    return [];
  }

  Future<ProfActionResponse> addQuestionToBank({
    required int courseId,
    required int unit,
    required String questionText,
    required String optionA,
    required String optionB,
    required String optionC,
    required String optionD,
    required String correctOption,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .post(
            Uri.parse(ApiConfig.profQuestionsUrl),
            headers: headers,
            body: jsonEncode({
              'course_id': courseId,
              'unit': unit,
              'question_type': 'MCQ',
              'question_txt': questionText.trim(),
              'option_a': optionA.trim(),
              'option_b': optionB.trim(),
              'option_c': optionC.trim(),
              'option_d': optionD.trim(),
              'correct_option': correctOption,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Question added to bank!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Failed to add question.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while saving question.',
      );
    }
  }

  Future<ProfActionResponse> updateQuestionInBank({
    required int questionId,
    required int courseId,
    required int unit,
    required String questionText,
    required String optionA,
    required String optionB,
    required String optionC,
    required String optionD,
    required String correctOption,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .put(
            Uri.parse('${ApiConfig.profQuestionsUrl}/$questionId'),
            headers: headers,
            body: jsonEncode({
              'course_id': courseId,
              'unit': unit,
              'question_type': 'MCQ',
              'question_txt': questionText.trim(),
              'option_a': optionA.trim(),
              'option_b': optionB.trim(),
              'option_c': optionC.trim(),
              'option_d': optionD.trim(),
              'correct_option': correctOption,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Question updated!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Failed to update question.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while updating question.',
      );
    }
  }

  Future<ProfActionResponse> deleteQuestionFromBank(int questionId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .delete(
            Uri.parse('${ApiConfig.profQuestionsUrl}/$questionId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ?? 'Question deleted.',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Could not delete question.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while deleting question.',
      );
    }
  }

  Future<ProfActionResponse> generateQuiz({
    required int courseId,
    required int numQuestions,
    List<int>? units,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .post(
            Uri.parse(ApiConfig.profGenerateQuizUrl),
            headers: headers,
            body: jsonEncode({
              'course_id': courseId,
              'num_questions': numQuestions,
              if (units != null && units.isNotEmpty) 'units': units,
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ProfActionResponse(
          success: true,
          message:
              data['message']?.toString() ?? 'Quiz generated successfully!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Quiz generation failed.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while generating quiz.',
      );
    }
  }

  Future<List<ProfDivisionItem>> fetchDivisions(int courseId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);

      var response = await http
          .get(
            Uri.parse('${ApiConfig.profDivisionsUrl}?course_id=$courseId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        response = await http
            .get(Uri.parse(ApiConfig.profDivisionsUrl), headers: headers)
            .timeout(const Duration(seconds: 30));
      }

      if (response.statusCode == 200) {
        debugPrint('DIVISIONS RAW: ${response.body}');
        final data = jsonDecode(response.body);
        final list = data is List
            ? data
            : (data['divisions'] as List? ?? data['data'] as List? ?? []);
        return list.map((d) => ProfDivisionItem.fromJson(d)).toList();
      }
    } catch (e) {
      debugPrint('DIVISIONS ERROR: $e');
    }
    return [];
  }

  Future<ProfActionResponse> publishQuiz({
    required int quizId,
    required int timeLimit,
    required List<ProfDivisionItem> selectedDivisions,
    required String startTime,
    required String endTime,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);

      final validIds = selectedDivisions
          .map((d) => d.id)
          .where((id) => id > 0)
          .toList();
      final divNames =
          selectedDivisions.map((d) => d.divisionName).toList();

      final payload = <String, dynamic>{
        'quiz_id': quizId,
        'time_limit': timeLimit,
        'duration': timeLimit,
        'start_time': startTime,
        'end_time': endTime,
        'division_ids': validIds,
        if (validIds.isNotEmpty) 'division_id': validIds.first,
        if (divNames.isNotEmpty) 'division': divNames.first,
        if (divNames.isNotEmpty) 'divisions': divNames,
      };

      debugPrint('PUBLISH PAYLOAD: ${jsonEncode(payload)}');

      var response = await http
          .post(
            Uri.parse('${ApiConfig.profQuizzesUrl}/$quizId/publish'),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 45));

      debugPrint(
          'PUBLISH RESPONSE 1 (${response.statusCode}): ${response.body}');

      // Fallback to /prof/publish-quiz if /prof/quizzes/<id>/publish fails
      if (response.statusCode != 200) {
        final fallbackResponse = await http
            .post(
              Uri.parse(ApiConfig.profPublishQuizUrl),
              headers: headers,
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 45));
        debugPrint(
            'PUBLISH RESPONSE 2 (${fallbackResponse.statusCode}): ${fallbackResponse.body}');
        if (fallbackResponse.statusCode == 200) {
          response = fallbackResponse;
        }
      }

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message:
              data['message']?.toString() ?? 'Quiz published to students!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ??
            'Publish failed (${response.statusCode}).',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while publishing quiz: $e',
      );
    }
  }

  Future<ProfActionResponse> deleteQuiz(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .delete(
            Uri.parse('${ApiConfig.profQuizzesUrl}/$quizId'),
            headers: headers,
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

  Future<List<ProfQuestionItem>> fetchQuizPreviewQuestions(
      ProfQuizItem quiz) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);

      if (quiz.quizToken.isNotEmpty) {
        final previewRes = await http
            .get(
              Uri.parse('${ApiConfig.profQuizPreviewUrl}/${quiz.quizToken}'),
              headers: headers,
            )
            .timeout(const Duration(seconds: 30));
        if (previewRes.statusCode == 200) {
          final list = _parseQuestionList(jsonDecode(previewRes.body));
          if (list.isNotEmpty) return list;
        }
      }

      return await fetchCourseQuestions(quiz.courseId);
    } catch (_) {}
    return [];
  }

  Future<List<ProfStudentSubmission>> fetchQuizSubmissions(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profQuizResultsUrl}/$quizId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List
            ? data
            : (data['results'] as List? ??
                data['submissions'] as List? ??
                []);
        return list.map((s) => ProfStudentSubmission.fromJson(s)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<ProfPendingStudent>> fetchPendingStudents(int quizId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profPendingStudentsUrl}/$quizId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List ? data : [];
        return list.map((s) => ProfPendingStudent.fromJson(s)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<ProfActionResponse> publishQuizResults(List<int> attemptIds) async {
    if (attemptIds.isEmpty) {
      return ProfActionResponse(
        success: false,
        message: 'No student attempts available to publish yet.',
      );
    }

    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .post(
            Uri.parse(ApiConfig.profPublishResultsUrl),
            headers: headers,
            body: jsonEncode({'attempt_ids': attemptIds}),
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