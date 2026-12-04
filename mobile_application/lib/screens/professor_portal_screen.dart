import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/auth_service.dart';
import '../services/professor_service.dart';
import 'login_screen.dart';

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

                  // 3 Gradient KPI Cards Side-by-Side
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

                  // Interactive Feature Cards
                  _dashboardActionCard(
                    icon: Icons.quiz_outlined,
                    iconBg: const Color(0xFFEDE9FE),
                    iconColor: const Color(0xFF635BFF),
                    title: 'Manage Questions',
                    subtitle:
                        'Add, edit, or remove questions from your personal question bank.',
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
                        'See all active quizzes, manage settings, schedule windows, and get shareable tokens.',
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
                        'Create Mid-Sem and End-Sem question papers with custom marks and unit filters.',
                    buttonLabel: 'Generate Paper',
                    buttonColor: const Color(0xFF635BFF),
                    onTap: () => _openPage(
                      ProfGenerateExamPaperPage(mappings: _mappings),
                    ),
                  ),
                  _dashboardActionCard(
                    icon: Icons.analytics_outlined,
                    iconBg: const Color(0xFFE0F2FE),
                    iconColor: const Color(0xFF0284C7),
                    title: 'Analytics & Reports',
                    subtitle:
                        'View class performance averages, attempt counts, and quiz breakdown.',
                    buttonLabel: 'Open Analytics',
                    buttonColor: const Color(0xFF0EA5E9),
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

// =============================================================================
// REUSABLE WEB-GRADE GRADIENT "FILTER OPTIONS" CARD
// Prefills School, Program & Department; leaves Semester & Course unselected!
// =============================================================================
class HierarchyFilterCard extends StatelessWidget {
  final List<ProfCourseMapping> mappings;
  final String? selectedSchool;
  final String? selectedProgram;
  final String? selectedDepartment;
  final String? selectedSemester;
  final int? selectedCourseId;
  final ValueChanged<String?> onSchoolChanged;
  final ValueChanged<String?> onProgramChanged;
  final ValueChanged<String?> onDepartmentChanged;
  final ValueChanged<String?> onSemesterChanged;
  final ValueChanged<int?> onCourseChanged;
  final Widget? footerWidget;

  const HierarchyFilterCard({
    super.key,
    required this.mappings,
    required this.selectedSchool,
    required this.selectedProgram,
    required this.selectedDepartment,
    required this.selectedSemester,
    required this.selectedCourseId,
    required this.onSchoolChanged,
    required this.onProgramChanged,
    required this.onDepartmentChanged,
    required this.onSemesterChanged,
    required this.onCourseChanged,
    this.footerWidget,
  });

  @override
  Widget build(BuildContext context) {
    final schools = mappings.map((m) => m.schoolName).toSet().toList();

    final programs = mappings
        .where((m) => selectedSchool == null || m.schoolName == selectedSchool)
        .map((m) => m.programName)
        .toSet()
        .toList();

    final departments = mappings
        .where((m) =>
            (selectedSchool == null || m.schoolName == selectedSchool) &&
            (selectedProgram == null || m.programName == selectedProgram))
        .map((m) => m.departmentName)
        .toSet()
        .toList();

    final semesters = mappings
        .where((m) =>
            (selectedSchool == null || m.schoolName == selectedSchool) &&
            (selectedProgram == null || m.programName == selectedProgram) &&
            (selectedDepartment == null ||
                m.departmentName == selectedDepartment))
        .map((m) => m.semesterName)
        .toSet()
        .toList();

    final seenCourseIds = <int>{};
    final courses = mappings.where((m) {
      final matchesParent =
          (selectedSchool == null || m.schoolName == selectedSchool) &&
              (selectedProgram == null || m.programName == selectedProgram) &&
              (selectedDepartment == null ||
                  m.departmentName == selectedDepartment) &&
              (selectedSemester != null && m.semesterName == selectedSemester);
      if (!matchesParent) return false;
      if (seenCourseIds.contains(m.courseId)) return false;
      seenCourseIds.add(m.courseId);
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFC4B5FD), Color(0xFF93C5FD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF635BFF).withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Filter Options',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 16),

            _buildLabeledStringDropdown(
              label: 'Select School:',
              hint: 'Select a school',
              value: schools.contains(selectedSchool) ? selectedSchool : null,
              items: schools,
              onChanged: onSchoolChanged,
            ),
            const SizedBox(height: 12),

            _buildLabeledStringDropdown(
              label: 'Select Program:',
              hint: 'Select a program',
              value:
                  programs.contains(selectedProgram) ? selectedProgram : null,
              items: programs,
              onChanged: onProgramChanged,
            ),
            const SizedBox(height: 12),

            _buildLabeledStringDropdown(
              label: 'Select Department:',
              hint: 'Select a department',
              value: departments.contains(selectedDepartment)
                  ? selectedDepartment
                  : null,
              items: departments,
              onChanged: onDepartmentChanged,
            ),
            const SizedBox(height: 12),

            _buildLabeledStringDropdown(
              label: 'Select Semester:',
              hint: 'Select a semester',
              value: semesters.contains(selectedSemester)
                  ? selectedSemester
                  : null,
              items: semesters,
              highlightUnselected: true,
              onChanged: onSemesterChanged,
            ),
            const SizedBox(height: 12),

            _buildLabeledCourseDropdown(
              label: 'Select Course:',
              hint: selectedSemester == null
                  ? 'Select a semester first'
                  : 'Select a course',
              value: courses.any((c) => c.courseId == selectedCourseId)
                  ? selectedCourseId
                  : null,
              courses: courses,
              enabled: selectedSemester != null,
              onChanged: onCourseChanged,
            ),

            if (footerWidget != null) ...[
              const SizedBox(height: 16),
              footerWidget!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLabeledStringDropdown({
    required String label,
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    bool highlightUnselected = false,
  }) {
    final needsSelection = highlightUnselected && value == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: items.isEmpty ? const Color(0xFFF1F5F9) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: needsSelection
                  ? const Color(0xFF818CF8)
                  : const Color(0xFFCBD5E1),
              width: needsSelection ? 1.4 : 1.0,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Color(0xFF475569),
              ),
              hint: Text(
                hint,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF94A3B8),
                ),
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              items: items
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: items.isEmpty ? null : onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabeledCourseDropdown({
    required String label,
    required String hint,
    required int? value,
    required List<ProfCourseMapping> courses,
    required bool enabled,
    required ValueChanged<int?> onChanged,
  }) {
    final needsSelection = enabled && value == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: !enabled ? const Color(0xFFF1F5F9) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: needsSelection
                  ? const Color(0xFF818CF8)
                  : const Color(0xFFCBD5E1),
              width: needsSelection ? 1.4 : 1.0,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: value,
              isExpanded: true,
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: enabled
                    ? const Color(0xFF475569)
                    : const Color(0xFF94A3B8),
              ),
              hint: Text(
                hint,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF94A3B8),
                ),
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              items: courses
                  .map(
                    (c) => DropdownMenuItem<int>(
                      value: c.courseId,
                      child: Text(c.courseName, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// DEDICATED PAGE 1: QUESTION BANK (WEB FILTER CARD + TABS + 2x2 OPTIONS)
// =============================================================================
class ProfQuestionBankPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuestionItem> initialQuestions;

  const ProfQuestionBankPage({
    super.key,
    required this.mappings,
    required this.initialQuestions,
  });

  @override
  State<ProfQuestionBankPage> createState() => _ProfQuestionBankPageState();
}

class _ProfQuestionBankPageState extends State<ProfQuestionBankPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  String _activeTab = 'mine';
  bool _isLoading = false;
  List<ProfQuestionItem> _myQuestions = [];
  List<ProfQuestionItem> _allCourseQuestions = [];

  @override
  void initState() {
    super.initState();
    if (widget.mappings.isNotEmpty) {
      final first = widget.mappings.first;
      _selectedSchool = first.schoolName;
      _selectedProgram = first.programName;
      _selectedDepartment = first.departmentName;
      _selectedSemester = null;
      _selectedCourseId = null;
    }
  }

  Future<void> _fetchQuestionsForSelectedCourse() async {
    if (_selectedCourseId == null) {
      setState(() {
        _myQuestions = [];
        _allCourseQuestions = [];
      });
      return;
    }

    setState(() => _isLoading = true);
    final results = await Future.wait([
      _profService.fetchMyQuestions(courseId: _selectedCourseId),
      _profService.fetchCourseQuestions(_selectedCourseId!),
    ]);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      final mine = results[0];
      final all = results[1];
      _allCourseQuestions = all;
      _myQuestions = mine.isNotEmpty ? mine : all;
    });
  }

  Future<void> _openQuestionEditorModal({ProfQuestionItem? existing}) async {
    final isEditing = existing != null;
    int courseId = existing?.courseId ??
        _selectedCourseId ??
        (widget.mappings.isNotEmpty ? widget.mappings.first.courseId : 0);
    int unit = existing?.unit ?? 1;
    String correct = ['A', 'B', 'C', 'D'].contains(existing?.correctOption)
        ? existing!.correctOption
        : 'A';

    final qCtrl = TextEditingController(text: existing?.questionText ?? '');
    final aCtrl = TextEditingController(text: existing?.optionA ?? '');
    final bCtrl = TextEditingController(text: existing?.optionB ?? '');
    final cCtrl = TextEditingController(text: existing?.optionC ?? '');
    final dCtrl = TextEditingController(text: existing?.optionD ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isEditing
              ? 'Edit Question #${existing.id}'
              : 'Add Question Manually'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.mappings.isNotEmpty)
                  DropdownButtonFormField<int>(
                    initialValue:
                        widget.mappings.any((m) => m.courseId == courseId)
                            ? courseId
                            : widget.mappings.first.courseId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Course',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.mappings
                        .map((m) => DropdownMenuItem<int>(
                              value: m.courseId,
                              child: Text(m.courseName),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => courseId = v);
                    },
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: qCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Question Text',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: aCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Option A',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Option B',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: cCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Option C',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: dCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Option D',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: correct,
                        decoration: const InputDecoration(
                          labelText: 'Correct Option',
                          border: OutlineInputBorder(),
                        ),
                        items: ['A', 'B', 'C', 'D']
                            .map((o) => DropdownMenuItem(
                                value: o, child: Text('Option $o')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => correct = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: [1, 2, 3, 4, 5].contains(unit) ? unit : 1,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          border: OutlineInputBorder(),
                        ),
                        items: [1, 2, 3, 4, 5]
                            .map((u) => DropdownMenuItem<int>(
                                  value: u,
                                  child: Text('Unit $u'),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => unit = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF635BFF),
                foregroundColor: Colors.white,
              ),
              child: Text(isEditing ? 'Update' : 'Save Question'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && qCtrl.text.trim().isNotEmpty) {
      final res = isEditing
          ? await _profService.updateQuestionInBank(
              questionId: existing.id,
              courseId: courseId,
              unit: unit,
              questionText: qCtrl.text,
              optionA: aCtrl.text,
              optionB: bCtrl.text,
              optionC: cCtrl.text,
              optionD: dCtrl.text,
              correctOption: correct,
            )
          : await _profService.addQuestionToBank(
              courseId: courseId,
              unit: unit,
              questionText: qCtrl.text,
              optionA: aCtrl.text,
              optionB: bCtrl.text,
              optionC: cCtrl.text,
              optionD: dCtrl.text,
              correctOption: correct,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? Colors.green : Colors.red,
        ),
      );
      if (res.success && _selectedCourseId != null) {
        _fetchQuestionsForSelectedCourse();
      }
    }
  }

  Future<void> _confirmDeleteQuestion(ProfQuestionItem q) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Question?'),
        content: Text('Delete Question #${q.id} from the question bank?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final res = await _profService.deleteQuestionFromBank(q.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      if (res.success) _fetchQuestionsForSelectedCourse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayedQuestions =
        _activeTab == 'mine' ? _myQuestions : _allCourseQuestions;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Question Bank'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (_selectedCourseId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _fetchQuestionsForSelectedCourse,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchQuestionsForSelectedCourse,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _openQuestionEditorModal(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text(
                      'Add Manually',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF635BFF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'CSV Bulk Upload & Template download are supported on the Web Portal.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Bulk CSV'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF635BFF),
                    side: const BorderSide(color: Color(0xFF635BFF)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            HierarchyFilterCard(
              mappings: widget.mappings,
              selectedSchool: _selectedSchool,
              selectedProgram: _selectedProgram,
              selectedDepartment: _selectedDepartment,
              selectedSemester: _selectedSemester,
              selectedCourseId: _selectedCourseId,
              onSchoolChanged: (v) => setState(() {
                _selectedSchool = v;
                _selectedProgram = null;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onProgramChanged: (v) => setState(() {
                _selectedProgram = v;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onDepartmentChanged: (v) => setState(() {
                _selectedDepartment = v;
                _selectedSemester = null;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onSemesterChanged: (v) => setState(() {
                _selectedSemester = v;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onCourseChanged: (v) {
                setState(() => _selectedCourseId = v);
                _fetchQuestionsForSelectedCourse();
              },
            ),
            const SizedBox(height: 16),

            if (_selectedCourseId != null) ...[
              Row(
                children: [
                  _pillTab(
                    label: 'My Questions (${_myQuestions.length})',
                    isSelected: _activeTab == 'mine',
                    onTap: () => setState(() => _activeTab = 'mine'),
                  ),
                  const SizedBox(width: 8),
                  _pillTab(
                    label:
                        'All Course Questions (${_allCourseQuestions.length})',
                    isSelected: _activeTab == 'all',
                    onTap: () => setState(() => _activeTab = 'all'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            if (_selectedCourseId == null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.filter_list_rounded,
                        size: 36, color: Color(0xFF635BFF)),
                    SizedBox(height: 8),
                    Text(
                      'Select a Semester and Course above',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'School, Program, and Department are prefilled. Pick your Semester and Course to load questions.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                  ],
                ),
              )
            else if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (displayedQuestions.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No questions found for this course.\nTap "+ Add Manually" at the top to add your first question.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              )
            else
              ...displayedQuestions.asMap().entries.map((entry) {
                return _buildStructuredQuestionCard(entry.key + 1, entry.value);
              }),
          ],
        ),
      ),
    );
  }

  Widget _pillTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF635BFF) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color:
                  isSelected ? const Color(0xFF635BFF) : Colors.grey.shade300,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStructuredQuestionCard(int displayNumber, ProfQuestionItem q) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '#$displayNumber',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Unit ${q.unit}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4F46E5),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    q.questionType,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4338CA),
                    ),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 30,
                  child: ElevatedButton(
                    onPressed: () => _openQuestionEditorModal(existing: q),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Edit',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 30,
                  child: ElevatedButton(
                    onPressed: () => _confirmDeleteQuestion(q),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Del',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              q.questionText,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _optionTile(
                    letter: 'A',
                    text: q.optionA,
                    isCorrect: q.correctOption == 'A',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _optionTile(
                    letter: 'B',
                    text: q.optionB,
                    isCorrect: q.correctOption == 'B',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _optionTile(
                    letter: 'C',
                    text: q.optionC,
                    isCorrect: q.correctOption == 'C',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _optionTile(
                    letter: 'D',
                    text: q.optionD,
                    isCorrect: q.correctOption == 'D',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionTile({
    required String letter,
    required String text,
    required bool isCorrect,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isCorrect ? const Color(0xFFDCFCE7) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCorrect ? const Color(0xFF22C55E) : const Color(0xFFE2E8F0),
          width: isCorrect ? 1.4 : 1,
        ),
      ),
      child: Text(
        isCorrect ? '$letter. $text ✓' : '$letter. $text',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: isCorrect ? FontWeight.bold : FontWeight.normal,
          color: isCorrect ? const Color(0xFF15803D) : const Color(0xFF334155),
          height: 1.25,
        ),
      ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 2: ALL YOUR GENERATED QUIZZES (VIEW QUIZ)
// =============================================================================
class ProfViewQuizzesPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> initialQuizzes;

  const ProfViewQuizzesPage({
    super.key,
    required this.mappings,
    required this.initialQuizzes,
  });

  @override
  State<ProfViewQuizzesPage> createState() => _ProfViewQuizzesPageState();
}

class _ProfViewQuizzesPageState extends State<ProfViewQuizzesPage> {
  final _profService = ProfessorService();
  bool _isLoading = false;
  List<ProfQuizItem> _quizzes = [];

  @override
  void initState() {
    super.initState();
    _quizzes = widget.initialQuizzes;
  }

  Future<void> _reloadQuizzes() async {
    setState(() => _isLoading = true);
    final data = await _profService.fetchDashboardData();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _quizzes = data.quizzes;
    });
  }

  Future<void> _openPublishDialog(ProfQuizItem quiz) async {
    final divisions = await _profService.fetchDivisions(quiz.courseId);
    if (!mounted) return;

    final selectedDivs = <ProfDivisionItem>[];
    if (divisions.isNotEmpty) selectedDivs.add(divisions.first);
    int timeLimit = quiz.timeLimit > 0 ? quiz.timeLimit : 15;
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(hours: 2));

    // HTML datetime-local ISO format expected by Flask: YYYY-MM-DDTHH:MM
    String formatHtmlIso(DateTime dt) {
      final y = dt.year.toString();
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final hr = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$y-$m-${d}T$hr:$min';
    }

    String formatReadable(DateTime dt) {
      return formatHtmlIso(dt).replaceFirst('T', ' ');
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Publish "${quiz.quizTitle}"'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Duration: $timeLimit mins',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Slider(
                  value: timeLimit.toDouble(),
                  min: 5,
                  max: 90,
                  divisions: 17,
                  label: '$timeLimit mins',
                  onChanged: (v) => setModalState(() => timeLimit = v.round()),
                ),
                const Text(
                  'Select Division(s):',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                if (divisions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'No divisions returned for this course.',
                      style: TextStyle(color: Colors.red, fontSize: 12.5),
                    ),
                  )
                else
                  ...divisions.map((div) {
                    final isChecked = selectedDivs.any(
                      (s) =>
                          s.divisionName == div.divisionName && s.id == div.id,
                    );
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('Division ${div.divisionName}'),
                      value: isChecked,
                      onChanged: (checked) {
                        setModalState(() {
                          if (checked == true) {
                            selectedDivs.add(div);
                          } else {
                            selectedDivs.removeWhere(
                              (s) =>
                                  s.divisionName == div.divisionName &&
                                  s.id == div.id,
                            );
                          }
                        });
                      },
                    );
                  }),
                const Divider(),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading:
                      const Icon(Icons.event_available, color: Colors.green),
                  title: const Text('Start Window'),
                  subtitle: Text(formatReadable(startDate)),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: startDate,
                      firstDate:
                          DateTime.now().subtract(const Duration(days: 1)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null && ctx.mounted) {
                      final t = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(startDate),
                      );
                      if (t != null) {
                        setModalState(() {
                          startDate = DateTime(
                              d.year, d.month, d.day, t.hour, t.minute);
                        });
                      }
                    }
                  },
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_busy, color: Colors.red),
                  title: const Text('End Window'),
                  subtitle: Text(formatReadable(endDate)),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: endDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null && ctx.mounted) {
                      final t = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(endDate),
                      );
                      if (t != null) {
                        setModalState(() {
                          endDate = DateTime(
                              d.year, d.month, d.day, t.hour, t.minute);
                        });
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selectedDivs.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
              ),
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final res = await _profService.publishQuiz(
        quizId: quiz.id,
        timeLimit: timeLimit,
        selectedDivisions: selectedDivs,
        startTime: formatHtmlIso(startDate),
        endTime: formatHtmlIso(endDate),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? Colors.green : Colors.red,
        ),
      );
      if (res.success) _reloadQuizzes();
    }
  }

  void _openPreviewSheet(ProfQuizItem quiz) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (_, scrollController) => FutureBuilder<List<ProfQuestionItem>>(
          future: _profService.fetchQuizPreviewQuestions(quiz),
          builder: (context, snapshot) {
            final qs = snapshot.data ?? [];
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              quiz.quizTitle,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (quiz.quizToken.isNotEmpty)
                              Text(
                                'Token: ${quiz.quizToken}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.indigo,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (quiz.quizToken.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: quiz.quizToken));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Quiz token copied!')),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy Token'),
                        ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : qs.isEmpty
                          ? const Center(
                              child: Text('No questions found to preview.'))
                          : ListView.builder(
                              controller: scrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: qs.length,
                              itemBuilder: (_, idx) {
                                final q = qs[idx];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Q${idx + 1}. ${q.questionText}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 6),
                                        if (q.optionA.isNotEmpty)
                                          Text('A) ${q.optionA}'),
                                        if (q.optionB.isNotEmpty)
                                          Text('B) ${q.optionB}'),
                                        if (q.optionC.isNotEmpty)
                                          Text('C) ${q.optionC}'),
                                        if (q.optionD.isNotEmpty)
                                          Text('D) ${q.optionD}'),
                                        const SizedBox(height: 6),
                                        Chip(
                                          label: Text(
                                              'Correct: ${q.correctOption}'),
                                          backgroundColor: Colors.green.shade50,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('All Your Generated Quizzes'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Generate New Quiz',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ProfGenerateQuizPage(mappings: widget.mappings),
                ),
              );
              if (mounted) _reloadQuizzes();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reloadQuizzes,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Review, schedule, publish, and manage all generated quizzes.',
                          style: TextStyle(color: Colors.black54, fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ProfGenerateQuizPage(
                                  mappings: widget.mappings),
                            ),
                          );
                          if (mounted) _reloadQuizzes();
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New Quiz'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_quizzes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: Center(
                        child: Text('No quizzes generated yet.'),
                      ),
                    )
                  else
                    ..._quizzes.map((q) => Card(
                          margin: const EdgeInsets.only(bottom: 14),
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        q.quizTitle,
                                        style: const TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      label: Text(
                                        q.isPublished ? 'Published' : 'Active',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: q.isPublished
                                              ? Colors.green.shade800
                                              : Colors.amber.shade900,
                                        ),
                                      ),
                                      backgroundColor: q.isPublished
                                          ? Colors.green.shade50
                                          : Colors.amber.shade50,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text('${q.courseName} • ${q.semesterName}'),
                                const SizedBox(height: 4),
                                Text(
                                  'Division: ${q.divisionName} • Qs: ${q.totalQuestions} • Generated: ${q.generatedOn}',
                                  style: const TextStyle(
                                      fontSize: 12.5, color: Colors.black54),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  q.startTime.isNotEmpty
                                      ? 'Window: ${q.startTime} → ${q.endTime}'
                                      : 'Scheduled Window: Unscheduled',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: q.startTime.isEmpty
                                        ? Colors.black45
                                        : Colors.green.shade800,
                                  ),
                                ),
                                const Divider(height: 20),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton(
                                      onPressed: q.isPublished
                                          ? null
                                          : () => _openPublishDialog(q),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade600,
                                        foregroundColor: Colors.white,
                                      ),
                                      child: Text(
                                          q.isPublished ? 'Published' : 'Publish'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () => _openPreviewSheet(q),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF2563EB),
                                        foregroundColor: Colors.white,
                                      ),
                                      child: const Text('Preview'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () async {
                                        final res = await _profService
                                            .deleteQuiz(q.id);
                                        if (!mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text(res.message)),
                                        );
                                        if (res.success) _reloadQuizzes();
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFFDC2626),
                                        foregroundColor: Colors.white,
                                      ),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 3: GENERATE QUIZ FORM (USES SHARED WEB-STYLE FILTER CARD)
// =============================================================================
class ProfGenerateQuizPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;

  const ProfGenerateQuizPage({super.key, required this.mappings});

  @override
  State<ProfGenerateQuizPage> createState() => _ProfGenerateQuizPageState();
}

class _ProfGenerateQuizPageState extends State<ProfGenerateQuizPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;
  final List<int> _selectedUnits = [];
  int _numQuestions = 10;
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    if (widget.mappings.isNotEmpty) {
      final first = widget.mappings.first;
      _selectedSchool = first.schoolName;
      _selectedProgram = first.programName;
      _selectedDepartment = first.departmentName;
      _selectedSemester = null;
      _selectedCourseId = null;
    }
  }

  Future<void> _submitGenerate() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a Semester and Course first.'),
        ),
      );
      return;
    }

    setState(() => _isGenerating = true);
    final res = await _profService.generateQuiz(
      courseId: _selectedCourseId!,
      numQuestions: _numQuestions,
      units: _selectedUnits,
    );
    if (!mounted) return;
    setState(() => _isGenerating = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );

    if (res.success) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Generate Quiz Form'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          HierarchyFilterCard(
            mappings: widget.mappings,
            selectedSchool: _selectedSchool,
            selectedProgram: _selectedProgram,
            selectedDepartment: _selectedDepartment,
            selectedSemester: _selectedSemester,
            selectedCourseId: _selectedCourseId,
            onSchoolChanged: (v) => setState(() {
              _selectedSchool = v;
              _selectedProgram = null;
              _selectedDepartment = null;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onProgramChanged: (v) => setState(() {
              _selectedProgram = v;
              _selectedDepartment = null;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onDepartmentChanged: (v) => setState(() {
              _selectedDepartment = v;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onSemesterChanged: (v) => setState(() {
              _selectedSemester = v;
              _selectedCourseId = null;
            }),
            onCourseChanged: (v) => setState(() => _selectedCourseId = v),
            footerWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Select Units (Optional):',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [1, 2, 3, 4, 5].map((u) {
                    return FilterChip(
                      label: Text('Unit $u'),
                      selected: _selectedUnits.contains(u),
                      onSelected: (sel) {
                        setState(() {
                          if (sel) {
                            _selectedUnits.add(u);
                          } else {
                            _selectedUnits.remove(u);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Number of Questions:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _numQuestions,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: [5, 10, 15, 20]
                          .map((n) => DropdownMenuItem<int>(
                                value: n,
                                child: Text('$n Questions'),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _numQuestions = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: (_isGenerating || _selectedCourseId == null)
                        ? null
                        : _submitGenerate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6B5B95),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      _isGenerating ? 'Generating...' : 'Generate Quiz',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 4: QUIZ RESPONSES & TRACKING (RESULTS)
// =============================================================================
class ProfResultsTrackingPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> quizzes;

  const ProfResultsTrackingPage({
    super.key,
    required this.mappings,
    required this.quizzes,
  });

  @override
  State<ProfResultsTrackingPage> createState() =>
      _ProfResultsTrackingPageState();
}

class _ProfResultsTrackingPageState extends State<ProfResultsTrackingPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  int? _selectedQuizId;
  String _activeTab = 'submitted';
  bool _loading = false;
  bool _isPublishing = false;

  List<ProfStudentSubmission> _submissions = [];
  List<ProfPendingStudent> _pendingStudents = [];

  @override
  void initState() {
    super.initState();
    if (widget.mappings.isNotEmpty) {
      final first = widget.mappings.first;
      _selectedSchool = first.schoolName;
      _selectedProgram = first.programName;
      _selectedDepartment = first.departmentName;
      _selectedSemester = null;
      _selectedCourseId = null;
    }
  }

  List<ProfQuizItem> _quizzesForSelectedCourse() {
    if (_selectedCourseId == null) return [];
    return widget.quizzes
        .where((q) => q.courseId == _selectedCourseId)
        .toList();
  }

  Future<void> _loadTracking(int quizId) async {
    setState(() {
      _selectedQuizId = quizId;
      _loading = true;
    });
    final res = await Future.wait([
      _profService.fetchQuizSubmissions(quizId),
      _profService.fetchPendingStudents(quizId),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _submissions = res[0] as List<ProfStudentSubmission>;
      _pendingStudents = res[1] as List<ProfPendingStudent>;
    });
  }

  Future<void> _publishAllResults() async {
    final ids =
        _submissions.map((s) => s.attemptId).where((id) => id > 0).toList();
    if (ids.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No student submissions available to publish yet.'),
        ),
      );
      return;
    }

    setState(() => _isPublishing = true);
    final res = await _profService.publishQuizResults(ids);
    if (!mounted) return;
    setState(() => _isPublishing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );
    if (res.success && _selectedQuizId != null) {
      _loadTracking(_selectedQuizId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courseQuizzes = _quizzesForSelectedCourse();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Quiz Responses & Tracking'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (_selectedQuizId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Responses',
              onPressed: () => _loadTracking(_selectedQuizId!),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (_selectedQuizId != null) {
            await _loadTracking(_selectedQuizId!);
          }
        },
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            HierarchyFilterCard(
              mappings: widget.mappings,
              selectedSchool: _selectedSchool,
              selectedProgram: _selectedProgram,
              selectedDepartment: _selectedDepartment,
              selectedSemester: _selectedSemester,
              selectedCourseId: _selectedCourseId,
              onSchoolChanged: (v) => setState(() {
                _selectedSchool = v;
                _selectedProgram = null;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onProgramChanged: (v) => setState(() {
                _selectedProgram = v;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onDepartmentChanged: (v) => setState(() {
                _selectedDepartment = v;
                _selectedSemester = null;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onSemesterChanged: (v) => setState(() {
                _selectedSemester = v;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onCourseChanged: (v) {
                setState(() {
                  _selectedCourseId = v;
                  _selectedQuizId = null;
                  _submissions = [];
                  _pendingStudents = [];
                });
                final qList = _quizzesForSelectedCourse();
                if (qList.isNotEmpty) {
                  _loadTracking(qList.first.id);
                }
              },
            ),
            const SizedBox(height: 14),

            if (_selectedCourseId == null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.fact_check_outlined,
                        size: 36, color: Color(0xFF635BFF)),
                    SizedBox(height: 8),
                    Text(
                      'Select a Semester and Course above',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Choose your Semester and Course to inspect quiz responses and publish grades.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                  ],
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEDE9FE), Color(0xFFDBEAFE)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFC7D2FE)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select Quiz:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (courseQuizzes.isEmpty)
                      const Text(
                        'No quizzes generated for this course yet.',
                        style: TextStyle(color: Colors.black54, fontSize: 13.5),
                      )
                    else
                      Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF94A3B8)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: courseQuizzes
                                    .any((q) => q.id == _selectedQuizId)
                                ? _selectedQuizId
                                : courseQuizzes.first.id,
                            isExpanded: true,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            items: courseQuizzes
                                .map((q) => DropdownMenuItem<int>(
                                      value: q.id,
                                      child: Text(
                                        '${q.quizTitle} (${q.isPublished ? "Published" : "Active"})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) _loadTracking(v);
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_selectedQuizId != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _statusPillTab(
                              label: 'Submitted (${_submissions.length})',
                              isSelected: _activeTab == 'submitted',
                              onTap: () =>
                                  setState(() => _activeTab = 'submitted'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _statusPillTab(
                              label:
                                  'Missing Submissions (${_pendingStudents.length})',
                              isSelected: _activeTab == 'missing',
                              onTap: () =>
                                  setState(() => _activeTab = 'missing'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: (_submissions.isEmpty || _isPublishing)
                              ? null
                              : _publishAllResults,
                          icon: const Icon(Icons.publish_rounded, size: 18),
                          label: Text(
                            _isPublishing
                                ? 'Publishing Results...'
                                : 'Publish All Results',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF635BFF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 24),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_activeTab == 'submitted') ...[
                        if (_submissions.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No students have submitted this quiz yet.\nOnce students complete the quiz, their scores and violation counts will appear here.',
                              textAlign: TextAlign.center,
                              style:
                                  TextStyle(color: Colors.black54, height: 1.4),
                            ),
                          )
                        else
                          ..._submissions
                              .map((sub) => _buildSubmittedCard(sub)),
                      ] else ...[
                        if (_pendingStudents.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No missing submissions for this quiz.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54),
                            ),
                          )
                        else
                          ..._pendingStudents
                              .map((st) => _buildMissingStudentCard(st)),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusPillTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF635BFF) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmittedCard(ProfStudentSubmission sub) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sub.studentName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: sub.isPublished
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  sub.isPublished ? 'Published' : 'Pending Release',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: sub.isPublished
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Enrollment: ${sub.enrollmentNo}',
            style: const TextStyle(fontSize: 12.5, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Chip(
                label: Text(
                  'Score: ${sub.score} / ${sub.totalMarks}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3730A3),
                  ),
                ),
                backgroundColor: const Color(0xFFEEF2FF),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Chip(
                label: Text(
                  'Violations: ${sub.violations}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: sub.violations > 0
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF15803D),
                  ),
                ),
                backgroundColor: sub.violations > 0
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFDCFCE7),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMissingStudentCard(ProfPendingStudent st) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_empty_rounded,
              color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  st.studentName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  '${st.enrollmentNo} • ${st.email}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          const Chip(
            label: Text(
              'Missing',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 5: GENERATE EXAM PAPER (USES SHARED WEB-STYLE FILTER CARD)
// =============================================================================
class ProfGenerateExamPaperPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;

  const ProfGenerateExamPaperPage({super.key, required this.mappings});

  @override
  State<ProfGenerateExamPaperPage> createState() =>
      _ProfGenerateExamPaperPageState();
}

class _ProfGenerateExamPaperPageState extends State<ProfGenerateExamPaperPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  String _examType = 'Mid-Semester Examination';
  int _questionCount = 10;
  bool _loadingPaper = false;
  List<ProfQuestionItem> _paperQuestions = [];

  @override
  void initState() {
    super.initState();
    if (widget.mappings.isNotEmpty) {
      final first = widget.mappings.first;
      _selectedSchool = first.schoolName;
      _selectedProgram = first.programName;
      _selectedDepartment = first.departmentName;
      _selectedSemester = null;
      _selectedCourseId = null;
    }
  }

  Future<void> _buildPaperPreview() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a Semester and Course first.'),
        ),
      );
      return;
    }
    setState(() => _loadingPaper = true);
    final allQs = await _profService.fetchCourseQuestions(_selectedCourseId!);
    if (!mounted) return;
    setState(() {
      _loadingPaper = false;
      _paperQuestions = allQs.take(_questionCount).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Generate Exam Paper'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          HierarchyFilterCard(
            mappings: widget.mappings,
            selectedSchool: _selectedSchool,
            selectedProgram: _selectedProgram,
            selectedDepartment: _selectedDepartment,
            selectedSemester: _selectedSemester,
            selectedCourseId: _selectedCourseId,
            onSchoolChanged: (v) => setState(() {
              _selectedSchool = v;
              _selectedProgram = null;
              _selectedDepartment = null;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onProgramChanged: (v) => setState(() {
              _selectedProgram = v;
              _selectedDepartment = null;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onDepartmentChanged: (v) => setState(() {
              _selectedDepartment = v;
              _selectedSemester = null;
              _selectedCourseId = null;
            }),
            onSemesterChanged: (v) => setState(() {
              _selectedSemester = v;
              _selectedCourseId = null;
            }),
            onCourseChanged: (v) => setState(() => _selectedCourseId = v),
            footerWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Examination Type:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _examType,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: const [
                        DropdownMenuItem(
                          value: 'Mid-Semester Examination',
                          child: Text('Mid-Semester Examination'),
                        ),
                        DropdownMenuItem(
                          value: 'End-Semester Examination',
                          child: Text('End-Semester Examination'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _examType = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Number of Questions:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _questionCount,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      items: [5, 10, 15, 20]
                          .map((n) => DropdownMenuItem<int>(
                                value: n,
                                child: Text('$n Questions'),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _questionCount = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: (_loadingPaper || _selectedCourseId == null)
                        ? null
                        : _buildPaperPreview,
                    icon: const Icon(Icons.description),
                    label: Text(
                      _loadingPaper
                          ? 'Building Paper...'
                          : 'Generate Paper Preview',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF635BFF),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_paperQuestions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '$_examType (${_paperQuestions.length} Questions)',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ..._paperQuestions.asMap().entries.map((e) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text('Q${e.key + 1}. ${e.value.questionText}'),
                    subtitle: Text(
                      'A) ${e.value.optionA}   B) ${e.value.optionB}\n'
                      'C) ${e.value.optionC}   D) ${e.value.optionD}',
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 6: MANAGE STUDENTS
// =============================================================================
class ProfManageStudentsPage extends StatelessWidget {
  final List<ProfCourseMapping> mappings;

  const ProfManageStudentsPage({super.key, required this.mappings});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Manage Students'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Assigned Courses & Student Cohorts',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (mappings.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No courses assigned yet.'),
              ),
            )
          else
            ...mappings.map((m) => Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF2D244C),
                      child: Icon(Icons.groups, color: Colors.white),
                    ),
                    title: Text(
                      m.courseName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${m.programName} • ${m.departmentName}\n${m.semesterName}',
                    ),
                  ),
                )),
        ],
      ),
    );
  }
}

// =============================================================================
// DEDICATED PAGE 7: ANALYTICS & REPORTS
// =============================================================================
class ProfAnalyticsPage extends StatelessWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> quizzes;
  final int questionBankCount;

  const ProfAnalyticsPage({
    super.key,
    required this.mappings,
    required this.quizzes,
    required this.questionBankCount,
  });

  @override
  Widget build(BuildContext context) {
    final publishedCount = quizzes.where((q) => q.isPublished).length;
    final totalAttempts =
        quizzes.fold<int>(0, (sum, q) => sum + q.attemptCount);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Analytics & Reports'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _row('Total Quizzes Conducted', '${quizzes.length}'),
                  const Divider(),
                  _row('Published Quizzes', '$publishedCount'),
                  const Divider(),
                  _row('Questions in Bank', '$questionBankCount'),
                  const Divider(),
                  _row('Total Student Attempts', '$totalAttempts'),
                  const Divider(),
                  _row('Assigned Courses', '${mappings.length}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Attempt Breakdown by Quiz',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          ...quizzes.map((q) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    q.quizTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle:
                      Text('${q.courseName} • Division: ${q.divisionName}'),
                  trailing: Chip(
                    label: Text('${q.attemptCount} attempts'),
                    backgroundColor: Colors.indigo.shade50,
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 15)),
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D244C),
            ),
          ),
        ],
      ),
    );
  }
}