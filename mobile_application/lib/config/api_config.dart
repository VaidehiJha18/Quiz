class ApiConfig {
  // Live Flask backend hosted on Render (no trailing slash)
  static const String baseUrl = 'https://quiz-backend-ce4h.onrender.com';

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

  // Professor endpoints (backend/routes/professor.py)
  static const String profAssignedMappingsUrl = '$baseUrl/prof/assigned-mappings';
  static const String profMyCoursesUrl = '$baseUrl/prof/my-courses';
  static const String profQuizzesUrl = '$baseUrl/prof/quizzes';
  static const String profQuizPreviewUrl = '$baseUrl/prof/quiz-preview';
  static const String profQuestionsUrl = '$baseUrl/prof/questions';
  static const String profGenerateQuizUrl = '$baseUrl/prof/generate';
  static const String profDivisionsUrl = '$baseUrl/prof/divisions';
  static const String profPublishQuizUrl = '$baseUrl/prof/publish-quiz';
  static const String profQuizResultsUrl = '$baseUrl/prof/quiz-results';
  static const String profPendingStudentsUrl = '$baseUrl/prof/quiz-pending-students';
  static const String profPublishResultsUrl = '$baseUrl/prof/publish-results';

  // Admin endpoints (backend/routes/admin.py)
  static const String adminStatsUrl = '$baseUrl/api/admin/stats';
  static const String adminUsersUrl = '$baseUrl/api/admin/users';
  static const String adminSchoolsUrl = '$baseUrl/api/admin/setup/schools';
}