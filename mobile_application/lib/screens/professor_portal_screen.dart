import 'package:flutter/material.dart';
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
  int _selectedTab = 0;

  bool _isLoading = true;
  String? _error;
  List<ProfCourseItem> _courses = [];
  List<ProfQuizItem> _quizzes = [];

  // Quick Generate state
  int? _selectedCourseId;
  int _numQuestions = 10;
  bool _isGenerating = false;

  // Results tab state
  int? _selectedResultQuizId;
  bool _loadingSubmissions = false;
  String? _submissionsError;
  List<ProfStudentSubmission> _submissions = [];

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final res = await _profService.fetchOverview();
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _courses = res.courses;
      _quizzes = res.quizzes;
      _error = res.error;

      if (_selectedCourseId == null && _courses.isNotEmpty) {
        _selectedCourseId = _courses.first.id;
      }
      if (_selectedResultQuizId == null && _quizzes.isNotEmpty) {
        _selectedResultQuizId = _quizzes.first.id;
        _loadSubmissions(_quizzes.first.id);
      }
    });
  }

  Future<void> _loadSubmissions(int quizId) async {
    setState(() {
      _selectedResultQuizId = quizId;
      _loadingSubmissions = true;
      _submissionsError = null;
    });

    final res = await _profService.fetchQuizSubmissions(quizId);
    if (!mounted) return;

    setState(() {
      _loadingSubmissions = false;
      _submissions = res.submissions;
      _submissionsError = res.error;
    });
  }

  Future<void> _handleGenerateQuiz() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an assigned course.')),
      );
      return;
    }

    setState(() => _isGenerating = true);
    final res = await _profService.generateQuiz(
      courseId: _selectedCourseId!,
      numQuestions: _numQuestions,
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
      await _loadOverview();
      if (mounted) setState(() => _selectedTab = 1);
    }
  }

  Future<void> _openPublishQuizDialog(ProfQuizItem quiz) async {
    final divisions = await _profService.fetchDivisions(quiz.courseId);
    if (!mounted) return;

    final selectedDivIds = <int>[];
    if (divisions.isNotEmpty) {
      selectedDivIds.add(divisions.first.id);
    }
    int timeLimit = quiz.timeLimit > 0 ? quiz.timeLimit : 15;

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
                Text('Duration: $timeLimit minutes'),
                Slider(
                  value: timeLimit.toDouble(),
                  min: 5,
                  max: 90,
                  divisions: 17,
                  label: '$timeLimit mins',
                  onChanged: (val) =>
                      setModalState(() => timeLimit = val.round()),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Target Division(s):',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                if (divisions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'No mapped divisions found for this course.',
                      style: TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  )
                else
                  ...divisions.map((div) {
                    final checked = selectedDivIds.contains(div.id);
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('Division ${div.divisionName}'),
                      value: checked,
                      onChanged: (val) {
                        setModalState(() {
                          if (val == true) {
                            selectedDivIds.add(div.id);
                          } else {
                            selectedDivIds.remove(div.id);
                          }
                        });
                      },
                    );
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selectedDivIds.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
              ),
              child: const Text('Publish Now'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final res = await _profService.publishQuiz(
        quizId: quiz.id,
        timeLimit: timeLimit,
        divisionIds: selectedDivIds,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? Colors.green : Colors.red,
        ),
      );
      if (res.success) _loadOverview();
    }
  }

  Future<void> _confirmDeleteQuiz(ProfQuizItem quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Quiz?'),
        content: Text('Delete "${quiz.quizTitle}" permanently?'),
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
      final res = await _profService.deleteQuiz(quiz.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      if (res.success) _loadOverview();
    }
  }

  Future<void> _handlePublishResults() async {
    if (_selectedResultQuizId == null) return;
    final res = await _profService.publishQuizResults(_selectedResultQuizId!);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );
    if (res.success) {
      _loadSubmissions(_selectedResultQuizId!);
    }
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
    final titles = ['Professor Hub', 'Manage Quizzes', 'Student Results'];

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text(titles[_selectedTab]),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadOverview,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _handleLogout,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(
              index: _selectedTab,
              children: [
                _buildOverviewTab(),
                _buildQuizzesTab(),
                _buildResultsTab(),
              ],
            ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTab,
        selectedItemColor: Colors.indigo,
        onTap: (idx) => setState(() => _selectedTab = idx),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: 'Overview',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.quiz_outlined),
            activeIcon: Icon(Icons.quiz),
            label: 'Quizzes',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.grading_outlined),
            activeIcon: Icon(Icons.grading),
            label: 'Results',
          ),
        ],
      ),
    );
  }

  // TAB 1: Professor Dashboard, Assigned Courses & Quick Generate
  Widget _buildOverviewTab() {
    final publishedCount = _quizzes
        .where((q) => q.status.toLowerCase() == 'published')
        .length;

    return RefreshIndicator(
      onRefresh: _loadOverview,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.indigo,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome, Prof. ${widget.userName}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Manage courses, generate quizzes, and publish marks',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // KPI Cards Row
          Row(
            children: [
              _statBox('Assigned Courses', '${_courses.length}', Colors.indigo),
              const SizedBox(width: 10),
              _statBox('Total Quizzes', '${_quizzes.length}', Colors.teal),
              const SizedBox(width: 10),
              _statBox('Published', '$publishedCount', Colors.green.shade700),
            ],
          ),
          const SizedBox(height: 16),

          // Quick Generate Quiz Card
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: Colors.indigo),
                      SizedBox(width: 8),
                      Text(
                        'Quick Generate Quiz',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _selectedCourseId,
                    decoration: InputDecoration(
                      labelText: 'Select Assigned Course',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    items: _courses
                        .map(
                          (c) => DropdownMenuItem<int>(
                            value: c.id,
                            child: Text(
                              '${c.courseName} (Sem ${c.semesterId})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => _selectedCourseId = val),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _numQuestions,
                    decoration: InputDecoration(
                      labelText: 'Number of Questions',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    items: [5, 10, 15, 20]
                        .map(
                          (n) => DropdownMenuItem<int>(
                            value: n,
                            child: Text('$n Questions'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _numQuestions = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _isGenerating ? null : _handleGenerateQuiz,
                      icon: const Icon(Icons.bolt),
                      label: Text(
                        _isGenerating ? 'Generating...' : 'Generate Quiz',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color color) {
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // TAB 2: Quizzes List (Publish to Divisions / View Results / Delete)
  Widget _buildQuizzesTab() {
    if (_quizzes.isEmpty) {
      return const Center(
        child: Text(
          'No quizzes generated yet.\nUse Quick Generate on the Overview tab.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.black54),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOverview,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _quizzes.length,
        itemBuilder: (context, index) {
          final q = _quizzes[index];
          final isPublished = q.status.toLowerCase() == 'published';

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          q.quizTitle,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Chip(
                        label: Text(
                          isPublished ? 'PUBLISHED' : 'DRAFT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isPublished
                                ? Colors.green.shade800
                                : Colors.orange.shade800,
                          ),
                        ),
                        backgroundColor: isPublished
                            ? Colors.green.shade50
                            : Colors.orange.shade50,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Course: ${q.courseName} • ${q.timeLimit} mins'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (!isPublished)
                        ElevatedButton.icon(
                          onPressed: () => _openPublishQuizDialog(q),
                          icon: const Icon(Icons.publish, size: 16),
                          label: const Text('Publish'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.indigo,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() => _selectedTab = 2);
                          _loadSubmissions(q.id);
                        },
                        icon: const Icon(Icons.analytics_outlined, size: 16),
                        label: const Text('Results'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        tooltip: 'Delete Quiz',
                        onPressed: () => _confirmDeleteQuiz(q),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // TAB 3: Student Submissions & Publish Results
  Widget _buildResultsTab() {
    if (_quizzes.isEmpty) {
      return const Center(
        child: Text('No quizzes available to inspect results.'),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              DropdownButtonFormField<int>(
                initialValue: _selectedResultQuizId,
                decoration: InputDecoration(
                  labelText: 'Select Quiz',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                items: _quizzes
                    .map(
                      (q) => DropdownMenuItem<int>(
                        value: q.id,
                        child: Text(
                          q.quizTitle,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) _loadSubmissions(val);
                },
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _submissions.isEmpty ? null : _handlePublishResults,
                  icon: const Icon(Icons.campaign),
                  label: const Text('Publish All Results to Students'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingSubmissions
              ? const Center(child: CircularProgressIndicator())
              : _submissionsError != null
                  ? Center(
                      child: Text(
                        _submissionsError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    )
                  : _submissions.isEmpty
                      ? const Center(
                          child: Text(
                            'No student submissions for this quiz yet.',
                            style: TextStyle(color: Colors.black54),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _submissions.length,
                          itemBuilder: (context, index) {
                            final sub = _submissions[index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                title: Text(
                                  sub.studentName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${sub.enrollmentNo} • Score: ${sub.score} / ${sub.totalMarks}',
                                ),
                                trailing: Chip(
                                  label: Text(
                                    sub.isPublished ? 'Published' : 'Pending',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  backgroundColor: sub.isPublished
                                      ? Colors.green.shade50
                                      : Colors.orange.shade50,
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}