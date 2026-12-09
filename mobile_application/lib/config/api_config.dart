class ApiConfig {
  // Live Flask backend hosted on Render (no trailing slash)
  static const String baseUrl = 'https://quiz-backend-ce4h.onrender.com';
    // static const String baseUrl = 'https://84q7s8w5-5000.inc1.devtunnels.ms/';
  // Auth endpoints (backend/routes/auth.py)
  static const String loginUrl = '$baseUrl/auth/login';
  static const String signupUrl = '$baseUrl/auth/signup';
  static const String logoutUrl = '$baseUrl/auth/logout';
  static const String profileUrl = '$baseUrl/auth/profile';

  // Student endpoints (backend/routes/student.py)
  static const String studentDashboardUrl = '$baseUrl/student/dashboard';
  static const String studentHistoryUrl = '$baseUrl/student/my-history';
  static const String studentResultUrl = '$baseUrl/student/result';
  static const String takeQuizUrl = '$baseUrl/student/take-quiz';
  static const String submitQuizUrl = '$baseUrl/student/submit-quiz';
  static const String violationUrl = '$baseUrl/student/api/quiz/violation';
  static const String syncAnswersUrl = '$baseUrl/student/sync-answers';
  static const String startQuizUrl = '$baseUrl/student/start-quiz';

  // Professor endpoints (backend/routes/professor.py)
  static const String profAssignedMappingsUrl = '$baseUrl/prof/assigned-mappings';
  static const String profMyCoursesUrl = '$baseUrl/prof/my-courses';
  static const String profQuizzesUrl = '$baseUrl/prof/quizzes';
  static const String profQuizPreviewUrl = '$baseUrl/prof/quiz-preview';
  static const String profQuestionsUrl = '$baseUrl/prof/questions';
  static const String profQuestionsBulkUploadUrl = '$baseUrl/prof/questions/bulk-upload';
  static const String profQuestionsCsvTemplateUrl = '$baseUrl/prof/questions/csv-template';
  static const String profGenerateQuizUrl = '$baseUrl/prof/generate';
  static const String profDivisionsUrl = '$baseUrl/prof/divisions';
  static const String profPublishQuizUrl = '$baseUrl/prof/publish-quiz';
  static const String profQuizResultsUrl = '$baseUrl/prof/quiz-results';
  static const String profPendingStudentsUrl = '$baseUrl/prof/quiz-pending-students';
  static const String profPublishResultsUrl = '$baseUrl/prof/publish-results';
  static const String profCourseRosterUrl = '$baseUrl/prof/course-roster';
  static const String profStudentHistoryUrl = '$baseUrl/prof/student-history';
  static const String profOverrideGradeUrl = '$baseUrl/prof/override-grade';
  static const String profAnalyticsUrl = '$baseUrl/prof/analytics';
  static const String profExportMarksUrl = '$baseUrl/prof/export-marks';
  static const String profGenerateCustomPaperUrl = '$baseUrl/prof/generate-custom-paper';
  static const String profPastPapersUrl = '$baseUrl/prof/past-papers';
  static const String profPaperDetailsUrl = '$baseUrl/prof/paper-details';
  static const String profExportPaperDocxUrl = '$baseUrl/prof/export-paper-docx';
  static const String profUploadPaperFileUrl = '$baseUrl/prof/upload-paper-file';

  // Admin endpoints (backend/routes/admin.py)
  static const String adminStatsUrl = '$baseUrl/api/admin/stats';
  static const String adminUsersUrl = '$baseUrl/api/admin/users';
  static const String adminSchoolsUrl = '$baseUrl/api/admin/setup/schools';
}