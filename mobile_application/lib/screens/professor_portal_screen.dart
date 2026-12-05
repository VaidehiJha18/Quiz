import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/professor_service.dart';
import 'login_screen.dart';
import 'professor/prof_analytics_page.dart';
import 'professor/prof_exam_paper_page.dart';
import 'professor/prof_question_bank_page.dart';
import 'professor/prof_quizzes_pages.dart';
import 'professor/prof_results_page.dart';
import 'professor/prof_students_page.dart';

class ProfessorPortalScreen extends StatefulWidget {
  final String userName;

  const ProfessorPortalScreen({super.key, required this.userName});

  @override
  State<ProfessorPortalScreen> createState() => _ProfessorPortalScreenState();
}

class _ProfessorPortalScreenState extends State<ProfessorPortalScreen> {
  final _profService = ProfessorService();
  final _authService = AuthService();

  bool _isLoading = true;
  String? _error;
  List<ProfCourseMapping> _mappings = [];
  List<ProfQuizItem> _quizzes = [];
  List<ProfQuestionItem> _bankQuestions = [];
  int _totalAttemptsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final data = await _profService.fetchDashboardData();
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _mappings = data.mappings;
      _quizzes = data.quizzes;
      _bankQuestions = data.bankQuestions;
      _totalAttemptsCount = data.totalAttemptsCount;
      _error = data.error;
    });
  }

  Future<void> _openPage(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (mounted) _loadDashboard();
  }

  Future<void> _handleLogout() async {
    await _authService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text(
          'Professor Dashboard',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadDashboard,
          ),
        ],
      ),
      drawer: _buildSidebarDrawer(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDashboard,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: _compactGradientKpi(
                          value: '${_quizzes.length}',
                          label: 'Quizzes\nConducted',
                          colors: const [Color(0xFFA18CD1), Color(0xFFFBC2EB)],
                          onTap: () => _openPage(
                            ProfViewQuizzesPage(
                              mappings: _mappings,
                              initialQuizzes: _quizzes,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _compactGradientKpi(
                          value: '${_bankQuestions.length}',
                          label: 'Questions\nin Bank',
                          colors: const [Color(0xFF84FAB0), Color(0xFF8FD3F4)],
                          onTap: () => _openPage(
                            ProfQuestionBankPage(
                              mappings: _mappings,
                              initialQuestions: _bankQuestions,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _compactGradientKpi(
                          value: '$_totalAttemptsCount',
                          label: 'Student\nAttempts',
                          colors: const [Color(0xFFF6D365), Color(0xFFFDA085)],
                          onTap: () => _openPage(
                            ProfResultsTrackingPage(
                              mappings: _mappings,
                              quizzes: _quizzes,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _dashboardActionCard(
                    icon: Icons.quiz_outlined,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'Manage Questions',
                    subtitle:
                        'Add manually, copy CSV template, or bulk upload questions into your bank.',
                    buttonLabel: 'View Questions',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfQuestionBankPage(
                        mappings: _mappings,
                        initialQuestions: _bankQuestions,
                      ),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.list_alt_rounded,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'View Quizzes',
                    subtitle:
                        'See all active quizzes, schedule windows, preview items, and share tokens.',
                    buttonLabel: 'View Quizzes',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfViewQuizzesPage(
                        mappings: _mappings,
                        initialQuizzes: _quizzes,
                      ),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.fact_check_outlined,
                    iconBg: const Color(0xFFDCFCE7),
                    iconColor: const Color(0xFF28A745),
                    title: 'View Detailed Results',
                    subtitle:
                        'Review individual student performance and publish final grades.',
                    buttonLabel: 'View Results',
                    buttonColor: const Color(0xFF28A745),
                    onTap: () => _openPage(
                      ProfResultsTrackingPage(
                        mappings: _mappings,
                        quizzes: _quizzes,
                      ),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.auto_awesome,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'Generate Quiz',
                    subtitle:
                        'Filter by School, Program, Department, Semester & Course to generate a quiz.',
                    buttonLabel: 'Generate Quiz',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfGenerateQuizPage(mappings: _mappings),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.description_outlined,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'Generate Exam Paper',
                    subtitle:
                        'Build Mid-Sem (20M) and End-Sem (40M) papers, import docs, and view past papers.',
                    buttonLabel: 'Generate Paper',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfGenerateExamPaperPage(mappings: _mappings),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.people_alt_outlined,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'Manage Students',
                    subtitle:
                        'View division rosters, inspect student quiz histories, and override grades.',
                    buttonLabel: 'View Roster',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfManageStudentsPage(mappings: _mappings),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.analytics_outlined,
                    iconBg: const Color(0xFFE0F2FE),
                    iconColor: const Color(0xFF0284C7),
                    title: 'Performance Analytics',
                    subtitle:
                        'Inspect turnout, grade distribution, question difficulty, and export CSV marks.',
                    buttonLabel: 'Open Analytics',
                    buttonColor: const Color(0xFF10B981),
                    onTap: () => _openPage(
                      ProfAnalyticsPage(
                        mappings: _mappings,
                        quizzes: _quizzes,
                        questionBankCount: _bankQuestions.length,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _compactGradientKpi({
    required String value,
    required String label,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 104,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashboardActionCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required Color buttonColor,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: iconColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Colors.black38,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF475569),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarDrawer() {
    return Drawer(
      backgroundColor: const Color(0xFF2D244C),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Quiz Portal',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Prof. ${widget.userName}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: Text(
                      'NAVIGATION',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6B5B95),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ListTile(
                      dense: true,
                      leading:
                          const Icon(Icons.home, color: Colors.white, size: 20),
                      title: const Text(
                        'Home Page',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.list_alt,
                    'View Quiz',
                    () => _openPage(
                      ProfViewQuizzesPage(
                        mappings: _mappings,
                        initialQuizzes: _quizzes,
                      ),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.auto_awesome,
                    'Generate Quiz',
                    () => _openPage(
                      ProfGenerateQuizPage(mappings: _mappings),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.description_outlined,
                    'Generate Exam Paper',
                    () => _openPage(
                      ProfGenerateExamPaperPage(mappings: _mappings),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.fact_check_outlined,
                    'Results',
                    () => _openPage(
                      ProfResultsTrackingPage(
                        mappings: _mappings,
                        quizzes: _quizzes,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 18, 12, 6),
                    child: Text(
                      'QUICK ACTIONS',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.people_outline,
                    'Manage Students',
                    () => _openPage(
                      ProfManageStudentsPage(mappings: _mappings),
                    ),
                  ),
                  _drawerNavTile(
                    Icons.bar_chart_rounded,
                    'Analytics',
                    () => _openPage(
                      ProfAnalyticsPage(
                        mappings: _mappings,
                        quizzes: _quizzes,
                        questionBankCount: _bankQuestions.length,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Logout'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD93848),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerNavTile(IconData icon, String label, VoidCallback onNavigate) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: Colors.white, size: 20),
      title: Text(
        label,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
      ),
      onTap: () {
        Navigator.pop(context);
        onNavigate();
      },
    );
  }
}