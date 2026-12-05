import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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
  final int marks;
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
    this.marks = 1,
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
      marks: int.tryParse(json['marks']?.toString() ?? '1') ?? 1,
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

class ProfStudentRosterItem {
  final int studentId;
  final String enrollmentNo;
  final String studentName;
  final String email;
  final int quizzesAttempted;
  final int totalQuizzes;
  final String quizzesAttemptedDisplay;
  final double? avgScore;
  final String status;

  ProfStudentRosterItem({
    required this.studentId,
    required this.enrollmentNo,
    required this.studentName,
    required this.email,
    required this.quizzesAttempted,
    required this.totalQuizzes,
    required this.quizzesAttemptedDisplay,
    required this.avgScore,
    required this.status,
  });

  factory ProfStudentRosterItem.fromJson(dynamic json) {
    final attempted =
        int.tryParse(json['quizzes_attempted']?.toString() ?? '0') ?? 0;
    final total = int.tryParse(json['total_quizzes']?.toString() ?? '0') ?? 0;
    return ProfStudentRosterItem(
      studentId: int.tryParse(json['student_id']?.toString() ?? '0') ?? 0,
      enrollmentNo: json['enrollment_no']?.toString() ?? '-',
      studentName: json['student_name']?.toString() ??
          json['name']?.toString() ??
          'Student',
      email: json['email']?.toString() ?? '',
      quizzesAttempted: attempted,
      totalQuizzes: total,
      quizzesAttemptedDisplay:
          json['quizzes_attempted_display']?.toString() ??
              '$attempted / $total',
      avgScore: json['avg_score'] != null
          ? double.tryParse(json['avg_score'].toString())
          : null,
      status: json['status']?.toString() ?? 'Not Attempted',
    );
  }
}

class ProfStudentHistoryEntry {
  final int attemptId;
  final String quizTitle;
  final double score;
  final double totalMarks;
  final String submitTime;
  final String status;

  ProfStudentHistoryEntry({
    required this.attemptId,
    required this.quizTitle,
    required this.score,
    required this.totalMarks,
    required this.submitTime,
    required this.status,
  });

  factory ProfStudentHistoryEntry.fromJson(dynamic json) {
    return ProfStudentHistoryEntry(
      attemptId: int.tryParse(json['attempt_id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Quiz',
      score: double.tryParse(json['total_score']?.toString() ??
              json['score']?.toString() ??
              '0') ??
          0.0,
      totalMarks:
          double.tryParse(json['total_marks']?.toString() ?? '10') ?? 10.0,
      submitTime: json['submit_time']?.toString() ??
          json['submitted_at']?.toString() ??
          '-',
      status: json['attempt_status']?.toString() ??
          json['status']?.toString() ??
          'Submitted',
    );
  }
}

class ProfAnalyticsQuizOption {
  final int quizId;
  final String quizTitle;

  ProfAnalyticsQuizOption({required this.quizId, required this.quizTitle});

  factory ProfAnalyticsQuizOption.fromJson(dynamic json) {
    return ProfAnalyticsQuizOption(
      quizId: int.tryParse(json['quiz_id']?.toString() ??
              json['id']?.toString() ??
              '0') ??
          0,
      quizTitle: json['quiz_title']?.toString() ?? 'Quiz',
    );
  }
}

class ProfAnalyticsDivisionOption {
  final int divisionId;
  final String divisionName;
  final List<ProfAnalyticsQuizOption> quizzes;

  ProfAnalyticsDivisionOption({
    required this.divisionId,
    required this.divisionName,
    required this.quizzes,
  });

  factory ProfAnalyticsDivisionOption.fromJson(dynamic json) {
    final rawQ = json['quizzes'] as List? ?? [];
    final rawName = json['division_name']?.toString() ??
        json['division']?.toString() ??
        'Division';
    final formattedName = rawName.toLowerCase().startsWith('division')
        ? rawName
        : 'Division $rawName';
    return ProfAnalyticsDivisionOption(
      divisionId: int.tryParse(json['division_id']?.toString() ??
              json['id']?.toString() ??
              '0') ??
          0,
      divisionName: formattedName,
      quizzes: rawQ.map((q) => ProfAnalyticsQuizOption.fromJson(q)).toList(),
    );
  }
}

class ProfAnalyticsCourseOption {
  final int courseId;
  final String courseName;
  final List<ProfAnalyticsDivisionOption> divisions;
  final List<ProfAnalyticsQuizOption> quizzes;

  ProfAnalyticsCourseOption({
    required this.courseId,
    required this.courseName,
    required this.divisions,
    required this.quizzes,
  });

  factory ProfAnalyticsCourseOption.fromJson(dynamic json) {
    final rawDivs = json['divisions'] as List? ?? [];
    final rawQ = json['quizzes'] as List? ?? [];
    return ProfAnalyticsCourseOption(
      courseId: int.tryParse(json['course_id']?.toString() ??
              json['id']?.toString() ??
              '0') ??
          0,
      courseName: json['course_name']?.toString() ?? 'Course',
      divisions:
          rawDivs.map((d) => ProfAnalyticsDivisionOption.fromJson(d)).toList(),
      quizzes: rawQ.map((q) => ProfAnalyticsQuizOption.fromJson(q)).toList(),
    );
  }
}

class ProfGradeBucket {
  final String bracket;
  final String label;
  final int count;
  final String colorHex;

  ProfGradeBucket({
    required this.bracket,
    required this.label,
    required this.count,
    required this.colorHex,
  });

  factory ProfGradeBucket.fromJson(dynamic json) {
    return ProfGradeBucket(
      bracket: json['bracket']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      count: int.tryParse(json['count']?.toString() ?? '0') ?? 0,
      colorHex: json['color']?.toString() ?? '#635BFF',
    );
  }
}

class ProfQuestionInsight {
  final int questionId;
  final String questionText;
  final int unit;
  final double correctPct;
  final int correctCount;
  final int totalResponses;

  ProfQuestionInsight({
    required this.questionId,
    required this.questionText,
    required this.unit,
    required this.correctPct,
    required this.correctCount,
    required this.totalResponses,
  });

  factory ProfQuestionInsight.fromJson(dynamic json) {
    return ProfQuestionInsight(
      questionId: int.tryParse(json['question_id']?.toString() ?? '0') ?? 0,
      questionText: json['question_txt']?.toString() ?? '',
      unit: int.tryParse(json['unit']?.toString() ?? '1') ?? 1,
      correctPct:
          double.tryParse(json['correct_pct']?.toString() ?? '0') ?? 0.0,
      correctCount: int.tryParse(json['correct_count']?.toString() ?? '0') ?? 0,
      totalResponses:
          int.tryParse(json['total_responses']?.toString() ?? '0') ?? 0,
    );
  }
}

class ProfQuizProgressionItem {
  final int quizId;
  final String quizTitle;
  final String shortLabel;
  final double averageScore;
  final double highestScore;
  final double lowestScore;
  final int attemptCount;

  ProfQuizProgressionItem({
    required this.quizId,
    required this.quizTitle,
    required this.shortLabel,
    required this.averageScore,
    required this.highestScore,
    required this.lowestScore,
    required this.attemptCount,
  });

  factory ProfQuizProgressionItem.fromJson(dynamic json) {
    return ProfQuizProgressionItem(
      quizId: int.tryParse(json['quiz_id']?.toString() ?? '0') ?? 0,
      quizTitle: json['quiz_title']?.toString() ?? 'Quiz',
      shortLabel: json['short_label']?.toString() ?? 'Q',
      averageScore:
          double.tryParse(json['average_score']?.toString() ?? '0') ?? 0.0,
      highestScore:
          double.tryParse(json['highest_score']?.toString() ?? '0') ?? 0.0,
      lowestScore:
          double.tryParse(json['lowest_score']?.toString() ?? '0') ?? 0.0,
      attemptCount: int.tryParse(json['attempt_count']?.toString() ?? '0') ?? 0,
    );
  }
}

class ProfSupportStudentItem {
  final int studentId;
  final String enrollmentNo;
  final String name;
  final double score;
  final String detailText;

  ProfSupportStudentItem({
    required this.studentId,
    required this.enrollmentNo,
    required this.name,
    required this.score,
    required this.detailText,
  });

  factory ProfSupportStudentItem.fromJson(dynamic json) {
    final avg = json['avg_score'] ?? json['score'] ?? 0;
    final past = json['past_scores']?.toString();
    final quizTitle = json['quiz_title']?.toString();
    return ProfSupportStudentItem(
      studentId: int.tryParse(json['student_id']?.toString() ?? '0') ?? 0,
      enrollmentNo: json['enrollment_no']?.toString() ?? '-',
      name: json['name']?.toString() ?? 'Student',
      score: double.tryParse(avg.toString()) ?? 0.0,
      detailText: (past != null && past.isNotEmpty)
          ? past
          : (quizTitle != null && quizTitle.isNotEmpty
              ? '$quizTitle • ${json['duration_formatted'] ?? ''}'
              : '-'),
    );
  }
}

class ProfRecentActivityItem {
  final String enrollmentNo;
  final String name;
  final String quizTitle;
  final double totalScore;
  final String submitTime;

  ProfRecentActivityItem({
    required this.enrollmentNo,
    required this.name,
    required this.quizTitle,
    required this.totalScore,
    required this.submitTime,
  });

  factory ProfRecentActivityItem.fromJson(dynamic json) {
    return ProfRecentActivityItem(
      enrollmentNo: json['enrollment_no']?.toString() ?? '-',
      name: json['name']?.toString() ?? 'Student',
      quizTitle: json['quiz_title']?.toString() ?? 'Quiz',
      totalScore:
          double.tryParse(json['total_score']?.toString() ?? '0') ?? 0.0,
      submitTime: json['submit_time']?.toString() ?? '-',
    );
  }
}

class ProfAnalyticsReport {
  final List<ProfAnalyticsCourseOption> availableCourses;
  final int totalQuizzes;
  final int totalAttempts;
  final int uniqueStudents;
  final int enrolledStudents;
  final String turnoutDisplay;
  final double averageScore;
  final double highestScore;
  final double lowestScore;
  final String avgDurationFormatted;
  final int atRiskCount;
  final List<ProfGradeBucket> gradeDistribution;
  final int distributionTotal;
  final ProfQuestionInsight? toughestQuestion;
  final ProfQuestionInsight? easiestQuestion;
  final List<ProfQuizProgressionItem> progression;
  final List<ProfSupportStudentItem> studentsNeedingSupport;
  final List<ProfRecentActivityItem> recentActivity;

  ProfAnalyticsReport({
    required this.availableCourses,
    required this.totalQuizzes,
    required this.totalAttempts,
    required this.uniqueStudents,
    required this.enrolledStudents,
    required this.turnoutDisplay,
    required this.averageScore,
    required this.highestScore,
    required this.lowestScore,
    required this.avgDurationFormatted,
    required this.atRiskCount,
    required this.gradeDistribution,
    required this.distributionTotal,
    this.toughestQuestion,
    this.easiestQuestion,
    required this.progression,
    required this.studentsNeedingSupport,
    required this.recentActivity,
  });

  factory ProfAnalyticsReport.fromJson(Map<String, dynamic> json) {
    final coursesRaw = json['available_courses'] as List? ?? [];
    final distRaw = json['grade_distribution'] as List? ?? [];
    final progRaw = json['progression'] as List? ?? [];
    final supportRaw = json['students_needing_support'] as List? ?? [];
    final recentRaw = json['recent_activity'] as List? ?? [];

    return ProfAnalyticsReport(
      availableCourses:
          coursesRaw.map((c) => ProfAnalyticsCourseOption.fromJson(c)).toList(),
      totalQuizzes:
          int.tryParse(json['total_quizzes']?.toString() ?? '0') ?? 0,
      totalAttempts:
          int.tryParse(json['total_attempts']?.toString() ?? '0') ?? 0,
      uniqueStudents:
          int.tryParse(json['unique_students']?.toString() ?? '0') ?? 0,
      enrolledStudents:
          int.tryParse(json['enrolled_students']?.toString() ?? '0') ?? 0,
      turnoutDisplay: json['turnout_display']?.toString() ?? '0 / 0 (0%)',
      averageScore:
          double.tryParse(json['average_score']?.toString() ?? '0') ?? 0.0,
      highestScore:
          double.tryParse(json['highest_score']?.toString() ?? '0') ?? 0.0,
      lowestScore:
          double.tryParse(json['lowest_score']?.toString() ?? '0') ?? 0.0,
      avgDurationFormatted:
          json['avg_duration_formatted']?.toString() ?? '0m 0s',
      atRiskCount:
          int.tryParse(json['at_risk_count']?.toString() ?? '0') ?? 0,
      gradeDistribution:
          distRaw.map((g) => ProfGradeBucket.fromJson(g)).toList(),
      distributionTotal:
          int.tryParse(json['distribution_total']?.toString() ?? '0') ?? 0,
      toughestQuestion: json['toughest_question'] != null
          ? ProfQuestionInsight.fromJson(json['toughest_question'])
          : null,
      easiestQuestion: json['easiest_question'] != null
          ? ProfQuestionInsight.fromJson(json['easiest_question'])
          : null,
      progression:
          progRaw.map((p) => ProfQuizProgressionItem.fromJson(p)).toList(),
      studentsNeedingSupport:
          supportRaw.map((s) => ProfSupportStudentItem.fromJson(s)).toList(),
      recentActivity:
          recentRaw.map((r) => ProfRecentActivityItem.fromJson(r)).toList(),
    );
  }
}

class ProfPastPaperItem {
  final int id;
  final String paperTitle;
  final String examType;
  final int totalMarks;
  final String academicYear;
  final String courseName;
  final String createdAt;

  ProfPastPaperItem({
    required this.id,
    required this.paperTitle,
    required this.examType,
    required this.totalMarks,
    required this.academicYear,
    required this.courseName,
    required this.createdAt,
  });

  factory ProfPastPaperItem.fromJson(dynamic json) {
    return ProfPastPaperItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      paperTitle: json['paper_title']?.toString() ?? 'Question Paper',
      examType: json['exam_type']?.toString() ?? 'mid_sem',
      totalMarks: int.tryParse(json['total_marks']?.toString() ?? '20') ?? 20,
      academicYear: json['academic_year']?.toString() ?? '2025-2026',
      courseName: json['course_name']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '-',
    );
  }
}

class ProfPaperQuestionLine {
  final String subLabel;
  final String questionText;
  final int marks;

  ProfPaperQuestionLine({
    required this.subLabel,
    required this.questionText,
    required this.marks,
  });

  factory ProfPaperQuestionLine.fromJson(dynamic json) {
    return ProfPaperQuestionLine(
      subLabel: json['sub_label']?.toString() ?? '',
      questionText: json['question_txt']?.toString() ?? '',
      marks: int.tryParse(json['marks']?.toString() ?? '0') ?? 0,
    );
  }
}

class ProfPaperSectionDetail {
  final String questionNumber;
  final String instructions;
  final int totalSectionMarks;
  final List<ProfPaperQuestionLine> mainQuestions;
  final List<ProfPaperQuestionLine> orQuestions;

  ProfPaperSectionDetail({
    required this.questionNumber,
    required this.instructions,
    required this.totalSectionMarks,
    required this.mainQuestions,
    required this.orQuestions,
  });

  factory ProfPaperSectionDetail.fromJson(dynamic json) {
    final mainRaw = json['main_questions'] as List? ?? [];
    final orRaw = json['or_questions'] as List? ?? [];
    return ProfPaperSectionDetail(
      questionNumber: json['question_number']?.toString() ?? 'Q',
      instructions: json['instructions']?.toString() ?? '',
      totalSectionMarks:
          int.tryParse(json['total_section_marks']?.toString() ?? '0') ?? 0,
      mainQuestions:
          mainRaw.map((q) => ProfPaperQuestionLine.fromJson(q)).toList(),
      orQuestions: orRaw.map((q) => ProfPaperQuestionLine.fromJson(q)).toList(),
    );
  }
}

class ProfPaperDetail {
  final int id;
  final String paperTitle;
  final int totalMarks;
  final String academicYear;
  final List<ProfPaperSectionDetail> sections;

  ProfPaperDetail({
    required this.id,
    required this.paperTitle,
    required this.totalMarks,
    required this.academicYear,
    required this.sections,
  });

  factory ProfPaperDetail.fromJson(dynamic json) {
    final secRaw = json['sections'] as List? ?? [];
    return ProfPaperDetail(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      paperTitle: json['paper_title']?.toString() ?? 'Question Paper',
      totalMarks: int.tryParse(json['total_marks']?.toString() ?? '0') ?? 0,
      academicYear: json['academic_year']?.toString() ?? '2025-2026',
      sections:
          secRaw.map((s) => ProfPaperSectionDetail.fromJson(s)).toList(),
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
  final int? createdId;

  ProfActionResponse({
    required this.success,
    required this.message,
    this.createdId,
  });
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

  static const String defaultCsvTemplate =
      'Question_Text,Question_Type,Unit,Marks,Bloom_Level,Course_Outcome,Option_A,Option_B,Option_C,Option_D,Correct_Option\n'
      '"What does ACID stand for in DBMS?",MCQ,1,1,Remember,CO1,"Atomicity Consistency Isolation Durability","Accuracy Consistency Integrity Durability","Atomicity Concurrency Isolation Data","None of the above",A\n'
      '"Which normal form eliminates transitive dependency?",MCQ,2,1,Understand,CO2,1NF,2NF,3NF,BCNF,C';

  Future<String> fetchCsvTemplate() async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .get(Uri.parse(ApiConfig.profQuestionsCsvTemplateUrl),
              headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
        return response.body;
      }
    } catch (_) {}
    return defaultCsvTemplate;
  }

  Future<ProfActionResponse> bulkUploadQuestionsCsv({
    required int courseId,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.profQuestionsBulkUploadUrl),
      );
      if (cookie != null && cookie.isNotEmpty) {
        request.headers['Cookie'] = cookie;
      }
      request.fields['course_id'] = '$courseId';
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          fileBytes,
          filename: fileName,
        ),
      );

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        data = {'message': response.body};
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final count = data['inserted_count'] ?? data['count'];
        final msg = count != null
            ? 'Success! $count questions uploaded to bank.'
            : (data['message']?.toString() ?? 'Questions uploaded!');
        return ProfActionResponse(success: true, message: msg);
      }

      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ??
            data['error']?.toString() ??
            'Bulk upload failed (${response.statusCode}).',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error during CSV upload: $e',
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
    required String quizTitle,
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

      final safeTitle =
          quizTitle.trim().isEmpty ? 'Quiz #$quizId' : quizTitle.trim();

      final payload = <String, dynamic>{
        'quiz_id': quizId,
        'quiz_title': safeTitle,
        'time_limit': timeLimit,
        'duration': timeLimit,
        'division_ids': validIds,
        'start_time': startTime,
        'end_time': endTime,
      };

      final response = await http
          .post(
            Uri.parse('${ApiConfig.profQuizzesUrl}/$quizId/publish'),
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 45));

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

  Future<ProfActionResponse> uploadPaperDocument({
    required int courseId,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.profUploadPaperFileUrl),
      );
      if (cookie != null && cookie.isNotEmpty) {
        request.headers['Cookie'] = cookie;
      }
      request.fields['course_id'] = '$courseId';
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          fileBytes,
          filename: fileName,
        ),
      );

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final imported = data['imported_count'] ?? data['count'] ?? 0;
        return ProfActionResponse(
          success: true,
          message: data['message']?.toString() ??
              'Imported $imported questions into course bank!',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['error']?.toString() ??
            data['message']?.toString() ??
            'Document upload failed.',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error uploading paper file: $e',
      );
    }
  }

  Future<ProfActionResponse> generateCustomExamPaper(
      Map<String, dynamic> blueprint) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .post(
            Uri.parse(ApiConfig.profGenerateCustomPaperUrl),
            headers: headers,
            body: jsonEncode(blueprint),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        final paperId = int.tryParse(data['paper_id']?.toString() ?? '0');
        return ProfActionResponse(
          success: true,
          message: 'Exam Paper #$paperId generated successfully!',
          createdId: paperId,
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['error']?.toString() ??
            data['message']?.toString() ??
            'Could not generate exam paper.',
      );
    } catch (e) {
      return ProfActionResponse(
        success: false,
        message: 'Network error generating paper: $e',
      );
    }
  }

  Future<List<ProfPastPaperItem>> fetchPastPapers({int? courseId}) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final uri = courseId != null
          ? Uri.parse('${ApiConfig.profPastPapersUrl}?course_id=$courseId')
          : Uri.parse(ApiConfig.profPastPapersUrl);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List? ?? [];
        return list.map((p) => ProfPastPaperItem.fromJson(p)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<ProfPaperDetail?> fetchPaperDetails(int paperId) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .get(
            Uri.parse('${ApiConfig.profPaperDetailsUrl}/$paperId'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return ProfPaperDetail.fromJson(jsonDecode(response.body));
      }
    } catch (_) {}
    return null;
  }

  Future<List<ProfStudentRosterItem>> fetchCourseRoster({
    required int courseId,
    int? divisionId,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final queryParams = <String, String>{
        'course_id': '$courseId',
        if (divisionId != null && divisionId > 0) 'division_id': '$divisionId',
      };
      final uri = Uri.parse(ApiConfig.profCourseRosterUrl)
          .replace(queryParameters: queryParams);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List ? data : (data['roster'] as List? ?? []);
        return list.map((r) => ProfStudentRosterItem.fromJson(r)).toList();
      }
    } catch (e) {
      debugPrint('ROSTER ERROR: $e');
    }
    return [];
  }

  Future<List<ProfStudentHistoryEntry>> fetchStudentCourseHistory({
    required int studentId,
    required int courseId,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final uri = Uri.parse(ApiConfig.profStudentHistoryUrl).replace(
        queryParameters: {
          'student_id': '$studentId',
          'course_id': '$courseId',
        },
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data is List ? data : (data['history'] as List? ?? []);
        return list.map((h) => ProfStudentHistoryEntry.fromJson(h)).toList();
      }
    } catch (e) {
      debugPrint('STUDENT HISTORY ERROR: $e');
    }
    return [];
  }

  Future<ProfActionResponse> overrideStudentGrade({
    required int attemptId,
    required double newScore,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final response = await http
          .post(
            Uri.parse(ApiConfig.profOverrideGradeUrl),
            headers: headers,
            body: jsonEncode({
              'attempt_id': attemptId,
              'new_score': newScore,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return ProfActionResponse(
          success: true,
          message:
              data['message']?.toString() ?? 'Grade updated successfully.',
        );
      }
      return ProfActionResponse(
        success: false,
        message: data['message']?.toString() ?? 'Failed to update grade.',
      );
    } catch (_) {
      return ProfActionResponse(
        success: false,
        message: 'Network error while updating grade.',
      );
    }
  }

  Future<ProfAnalyticsReport?> fetchDetailedAnalytics({
    int? courseId,
    int? divisionId,
    int? quizId,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final queryParams = <String, String>{
        if (courseId != null && courseId > 0) 'course_id': '$courseId',
        if (divisionId != null && divisionId > 0) 'division_id': '$divisionId',
        if (quizId != null && quizId > 0) 'quiz_id': '$quizId',
      };
      final uri = Uri.parse(ApiConfig.profAnalyticsUrl)
          .replace(queryParameters: queryParams.isEmpty ? null : queryParams);

      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) {
          return ProfAnalyticsReport.fromJson(data);
        }
      }
    } catch (e) {
      debugPrint('ANALYTICS ERROR: $e');
    }
    return null;
  }

  Future<String> exportStudentMarksCsv({
    int? courseId,
    int? divisionId,
    int? quizId,
  }) async {
    try {
      final cookie = await _authService.getSessionCookie();
      final headers = _buildHeaders(cookie);
      final queryParams = <String, String>{
        if (courseId != null && courseId > 0) 'course_id': '$courseId',
        if (divisionId != null && divisionId > 0) 'division_id': '$divisionId',
        if (quizId != null && quizId > 0) 'quiz_id': '$quizId',
      };
      final uri = Uri.parse(ApiConfig.profExportMarksUrl)
          .replace(queryParameters: queryParams.isEmpty ? null : queryParams);

      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final rows = decoded is List ? decoded : <dynamic>[];
        if (rows.isEmpty) return '';

        final first = rows.first as Map<String, dynamic>;
        final keys = first.keys.toList();
        final buffer = StringBuffer();
        buffer.writeln(keys.join(','));
        for (final r in rows) {
          if (r is Map<String, dynamic>) {
            final line = keys.map((k) {
              final val = (r[k] ?? '').toString().replaceAll('"', '""');
              return '"$val"';
            }).join(',');
            buffer.writeln(line);
          }
        }
        return buffer.toString();
      }
    } catch (e) {
      debugPrint('EXPORT CSV ERROR: $e');
    }
    return '';
  }
}