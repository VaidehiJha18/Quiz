import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/student_service.dart';
import 'login_screen.dart';
import 'student_result_screen.dart';
import 'take_quiz_screen.dart';

class StudentPortalScreen extends StatefulWidget {
  final String userName;

  const StudentPortalScreen({super.key, required this.userName});

  @override
  State<StudentPortalScreen> createState() => _StudentPortalScreenState();
}

class _StudentPortalScreenState extends State<StudentPortalScreen> {
  final _studentService = StudentService();
  int _selectedTab = 0;

  bool _loadingQuizzes = true;
  String? _quizError;
  List<StudentQuizItem> _quizzes = [];

  bool _loadingHistory = true;
  String? _historyError;
  List<QuizHistoryItem> _history = [];
  String _historyFilter = 'All';

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    await Future.wait([
      _loadDashboardQuizzes(),
      _loadHistory(),
    ]);
  }

  Future<void> _loadDashboardQuizzes() async {
    setState(() {
      _loadingQuizzes = true;
      _quizError = null;
    });
    final res = await _studentService.fetchDashboardQuizzes();
    if (!mounted) return;
    setState(() {
      _loadingQuizzes = false;
      _quizzes = res.quizzes;
      _quizError = res.error;
    });
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    final res = await _studentService.fetchQuizHistory();
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      _history = res.items;
      _historyError = res.error;
    });
  }

  Future<void> _handleLogout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

Future<void> _onStartQuizTap(StudentQuizItem quiz) async {
  if (quiz.computedStatus == 'upcoming') {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This quiz has not started yet. Check the start time.'),
      ),
    );
    return;
  }

  if (quiz.quizToken.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Quiz token is missing. Pull down to refresh.'),
      ),
    );
    return;
  }

  final startConfirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(quiz.quizTitle),
      content: Text(
        'Course: ${quiz.course}\n'
        'Questions: ${quiz.totalQuestions}\n'
        'Duration: ${quiz.timeLimit} mins\n\n'
        'Proctoring Rules:\n'
        '• The timer starts immediately once you begin.\n'
        '• Switching apps or minimizing the screen logs a violation.\n'
        '• 3 violations will auto-submit your quiz.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.indigo,
            foregroundColor: Colors.white,
          ),
          child: const Text('Begin Quiz'),
        ),
      ],
    ),
  );

  if (startConfirmed == true && mounted) {
    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TakeQuizScreen(
          quizToken: quiz.quizToken,
          fallbackTitle: quiz.quizTitle,
          fallbackTimeLimit: quiz.timeLimit,
        ),
      ),
    );

    if (completed == true) {
      _loadAllData();
    }
  }
}

  @override
  Widget build(BuildContext context) {
    final titles = ['Available Quizzes', 'Quiz History', 'Published Results'];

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
            onPressed: _loadAllData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _handleLogout,
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedTab,
        children: [
          _buildQuizzesTab(),
          _buildHistoryTab(),
          _buildPublishedResultsTab(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTab,
        selectedItemColor: Colors.indigo,
        onTap: (index) => setState(() => _selectedTab = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment_outlined),
            activeIcon: Icon(Icons.assignment),
            label: 'Quizzes',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_outlined),
            activeIcon: Icon(Icons.history),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.analytics_outlined),
            activeIcon: Icon(Icons.analytics),
            label: 'Results',
          ),
        ],
      ),
    );
  }

  // TAB 1: Dashboard & Available Quizzes
  Widget _buildQuizzesTab() {
    if (_loadingQuizzes) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _loadDashboardQuizzes,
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
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.white,
                    child: Text(
                      widget.userName.isNotEmpty
                          ? widget.userName[0].toUpperCase()
                          : 'S',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome, ${widget.userName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_quizzes.length} active or upcoming quiz(zes)',
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_quizError != null)
            Center(child: Text(_quizError!, style: const TextStyle(color: Colors.red)))
          else if (_quizzes.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(
                child: Text(
                  'No active quizzes assigned right now.',
                  style: TextStyle(color: Colors.black54, fontSize: 15),
                ),
              ),
            )
          else
            ..._quizzes.map((quiz) {
              final isAvailable = quiz.computedStatus == 'available';
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              quiz.quizTitle,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(
                              isAvailable ? 'AVAILABLE' : 'UPCOMING',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isAvailable
                                    ? Colors.green.shade800
                                    : Colors.orange.shade800,
                              ),
                            ),
                            backgroundColor: isAvailable
                                ? Colors.green.shade50
                                : Colors.orange.shade50,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Course: ${quiz.course}'),
                      Text('Professor: ${quiz.teacher}'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.help_outline, size: 16, color: Colors.black54),
                          const SizedBox(width: 4),
                          Text('${quiz.totalQuestions} Qs'),
                          const SizedBox(width: 16),
                          const Icon(Icons.timer_outlined, size: 16, color: Colors.black54),
                          const SizedBox(width: 4),
                          Text('${quiz.timeLimit} mins'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => _onStartQuizTap(quiz),
                          icon: Icon(isAvailable ? Icons.play_arrow : Icons.schedule),
                          label: Text(isAvailable ? 'Start Quiz' : 'Scheduled'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                isAvailable ? Colors.indigo : Colors.grey.shade400,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // TAB 2: Quiz History (All / Completed / Missed)
  Widget _buildHistoryTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = _history.where((item) {
      if (_historyFilter == 'All') return true;
      return item.status.toLowerCase() == _historyFilter.toLowerCase();
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: ['All', 'Completed', 'Missed'].map((label) {
              final selected = _historyFilter == label;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) => setState(() => _historyFilter = label),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          if (_historyError != null)
            Center(child: Text(_historyError!, style: const TextStyle(color: Colors.red)))
          else if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(
                child: Text(
                  'No quiz history records found.',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            )
          else
            ...filtered.map((item) {
              final isMissed = item.status.toLowerCase() == 'missed';
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  title: Text(
                    item.quizTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Course: ${item.course} • Prof: ${item.teacher}\n'
                      'Status: ${isMissed ? "Missed" : (item.isPublished ? "Result Published (Score: ${item.totalScore})" : "Result Pending")}',
                    ),
                  ),
                  trailing: (!isMissed && item.isPublished && item.attemptId != null)
                      ? ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StudentResultScreen(
                                  attemptId: item.attemptId!,
                                  quizTitle: item.quizTitle,
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.indigo,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Result'),
                        )
                      : Chip(
                          label: Text(
                            isMissed ? 'Missed' : 'Pending',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // TAB 3: Published Results & Insights
  Widget _buildPublishedResultsTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    final published = _history
        .where((item) => item.isPublished && item.attemptId != null)
        .toList();

    if (published.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No published results yet.\nOnce your professor publishes marks, scorecards and weak-area insights will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 15),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: published.length,
        itemBuilder: (context, index) {
          final item = published[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: CircleAvatar(
                backgroundColor: Colors.indigo.shade50,
                child: const Icon(Icons.emoji_events, color: Colors.indigo),
              ),
              title: Text(
                item.quizTitle,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${item.course} • Score: ${item.totalScore} / ${item.totalQuestions}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StudentResultScreen(
                      attemptId: item.attemptId!,
                      quizTitle: item.quizTitle,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}