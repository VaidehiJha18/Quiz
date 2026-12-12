
//vaidehi
import 'dart:async';
import 'package:flutter/material.dart';
import '../models/student_quiz_models.dart';
import '../services/auth_service.dart';
import '../services/student_service.dart';
import 'login_screen.dart';
import 'student_result_screen.dart';
import 'take_quiz_screen.dart';

class StudentPortalScreen extends StatefulWidget {
  final String studentId;
  final String? userName;
  final String? authToken;
  final String? cookieHeader;
  final StudentProfile? initialProfile;
  final VoidCallback? onLogout;

  const StudentPortalScreen({
    super.key,
    this.studentId = '',
    this.userName,
    this.authToken,
    this.cookieHeader,
    this.initialProfile,
    this.onLogout,
  });

  @override
  State<StudentPortalScreen> createState() => _StudentPortalScreenState();
}

class _StudentPortalScreenState extends State<StudentPortalScreen> {
  static const List<String> _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  late final StudentService _studentService;
  Timer? _scheduleTimer;
  int _navIndex = 0;
  String _historyFilter = 'all';

  bool _loading = true;
  String? _error;

  StudentProfile? _profile;
  StudentKpis _kpis = StudentKpis(
    activeQuizzes: 0,
    completed: 0,
    missed: 0,
    publishedResults: 0,
  );
  List<AvailableQuizItem> _availableQuizzes = [];
  List<StudentHistoryItem> _history = [];

  @override
  void initState() {
    super.initState();
    _studentService = StudentService(
      authToken: widget.authToken,
      cookieHeader: widget.cookieHeader,
    );
    _profile = widget.initialProfile ??
        StudentProfile(
          id: widget.studentId,
          name: (widget.userName != null && widget.userName!.isNotEmpty)
              ? widget.userName!
              : 'Student',
          enrollmentNo: 'N/A',
          email: '',
          division: '',
        );
    _scheduleTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _loading || _error != null) return;
      final now = DateTime.now();
      final filtered =
          _availableQuizzes.where((q) => !_isQuizExpired(q, now)).toList();
      if (filtered.length != _availableQuizzes.length) {
        setState(() {
          _availableQuizzes = filtered;
          _kpis = _studentService.computeKpis(
            available: filtered,
            history: _history,
          );
        });
      } else if (_availableQuizzes.isNotEmpty) {
        setState(() {});
      }
    });
    _loadPortalData();
  }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    super.dispose();
  }

  String _formatTwelveHour(DateTime dt) {
    final local = dt.toLocal();
    final hour24 = local.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  String _formatShortDate(DateTime dt) {
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = _monthNames[local.month - 1];
    return '$day $month ${local.year}';
  }

  String _formatScheduleDateLine(AvailableQuizItem quiz) {
    final start = quiz.startTime;
    final end = quiz.endTime;
    if (start != null && end != null) {
      final sameDay = start.year == end.year &&
          start.month == end.month &&
          start.day == end.day;
      if (sameDay) {
        return _formatShortDate(start);
      }
      return '${_formatShortDate(start)} – ${_formatShortDate(end)}';
    }
    if (start != null) return _formatShortDate(start);
    return quiz.windowText;
  }

  String _formatScheduleTimeRangeLine(AvailableQuizItem quiz) {
    final start = quiz.startTime;
    final end = quiz.endTime;
    if (start != null && end != null) {
      return '${_formatTwelveHour(start)} – ${_formatTwelveHour(end)}';
    }
    return '';
  }

  String _formatDueLabel(AvailableQuizItem quiz) {
    final end = quiz.endTime;
    if (end != null) {
      return 'Closes ${_formatTwelveHour(end)}';
    }
    return 'Due: ${quiz.dueDateText}';
  }

  bool _isSessionReplacedError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('(401)') ||
        text.contains('401') ||
        text.contains('logged out because this account logged in on another device') ||
        text.contains('session_replaced');
  }

  Future<void> _forceLogoutDueToOtherDevice({
    String message =
        'You have been logged out because your account logged in on another device.',
  }) async {
    await AuthService().clearLocalSession();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  bool _isQuizExpired(AvailableQuizItem quiz, DateTime now) {
    final normalizedStatus = quiz.status.trim().toLowerCase();
    if (normalizedStatus == 'expired' ||
        normalizedStatus == 'closed' ||
        normalizedStatus == 'ended' ||
        normalizedStatus == 'completed') {
      return true;
    }
    if (quiz.endTime != null && now.isAfter(quiz.endTime!)) {
      return true;
    }
    return false;
  }

  bool _isQuizUpcoming(AvailableQuizItem quiz, DateTime now) {
    if (_isQuizExpired(quiz, now)) return false;
    if (quiz.startTime != null) {
      return now.isBefore(quiz.startTime!);
    }
    return quiz.status.trim().toLowerCase() == 'upcoming';
  }

  bool _canStartQuizNow(AvailableQuizItem quiz, DateTime now) {
    if (_isQuizExpired(quiz, now)) return false;
    if (_isQuizUpcoming(quiz, now)) return false;
    return true;
  }

  String _displayQuizStatus(AvailableQuizItem quiz, DateTime now) {
    if (_isQuizUpcoming(quiz, now)) return 'UPCOMING';
    final normalized = quiz.status.trim().toLowerCase();
    if (normalized.isNotEmpty && normalized != 'upcoming') {
      return quiz.status.toUpperCase();
    }
    return 'AVAILABLE';
  }

  Future<void> _loadPortalData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        _studentService.fetchAvailableQuizzes(),
        _studentService.fetchQuizHistory(),
        _studentService.fetchStudentProfile().catchError((_) => null),
      ]);

      final now = DateTime.now();
      final rawAvailable = results[0] as List<AvailableQuizItem>;
      final visibleAvailable =
          rawAvailable.where((q) => !_isQuizExpired(q, now)).toList();
      final history = results[1] as List<StudentHistoryItem>;
      final fetchedProfile = results[2] as StudentProfile?;
      final kpis = _studentService.computeKpis(
        available: visibleAvailable,
        history: history,
      );

      if (!mounted) return;
      setState(() {
        if (fetchedProfile != null) {
          _profile = fetchedProfile;
        }
        _availableQuizzes = visibleAvailable;
        _history = history;
        _kpis = kpis;
        _loading = false;
      });
    } catch (e) {
      if (_isSessionReplacedError(e)) {
        await _forceLogoutDueToOtherDevice();
        return;
      }
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _handleLogout() async {
    if (widget.onLogout != null) {
      widget.onLogout!();
      return;
    }
    await AuthService().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _openQuizByToken(
    String rawTokenOrUrl, {
    String? fallbackTitle,
  }) async {
    final token = StudentService.extractQuizToken(rawTokenOrUrl);
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid quiz code or link.')),
      );
      return;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TakeQuizScreen(
          token: token,
          studentId: widget.studentId,
          authToken: widget.authToken,
          cookieHeader: widget.cookieHeader,
          fallbackTitle: fallbackTitle,
        ),
      ),
    );

    _loadPortalData();
  }

  List<StudentHistoryItem> get _filteredHistory {
    if (_historyFilter == 'completed') {
      return _history
          .where((h) => h.status.contains('complet') || h.isPublished)
          .toList();
    }
    if (_historyFilter == 'missed') {
      return _history.where((h) => h.status.contains('miss')).toList();
    }
    return _history;
  }

  List<StudentHistoryItem> get _publishedResults {
    return _history
        .where((h) => h.isPublished || h.status.contains('publish'))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Available Quizzes', 'Quiz History', 'Published Results'];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF3F51B5),
        foregroundColor: Colors.white,
        title: Text(titles[_navIndex]),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadPortalData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _handleLogout,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorState()
              : RefreshIndicator(
                  onRefresh: _loadPortalData,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildProfileAndKpis(),
                      const SizedBox(height: 16),
                      if (_navIndex == 0) _buildAvailableQuizzesTab(),
                      if (_navIndex == 1) _buildHistoryTab(),
                      if (_navIndex == 2) _buildPublishedResultsTab(),
                    ],
                  ),
                ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: (idx) => setState(() => _navIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.quiz_outlined),
            label: 'Quizzes',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Results'),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loadPortalData,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileAndKpis() {
    final profile = _profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF3F51B5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white,
                child: Text(
                  (profile?.name.isNotEmpty == true ? profile!.name[0] : 'S')
                      .toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF3F51B5),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome, ${profile?.name ?? 'Student'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Enrollment: ${profile?.enrollmentNo ?? 'N/A'}${profile?.division.isNotEmpty == true ? ' • Div ${profile!.division}' : ''}',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    if ((profile?.email ?? '').isNotEmpty)
                      Text(
                        profile!.email,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: [
            _KpiCard(
              label: 'Active Quizzes',
              value: _kpis.activeQuizzes.toString(),
              color: const Color(0xFF3F51B5),
            ),
            _KpiCard(
              label: 'Completed',
              value: _kpis.completed.toString(),
              color: Colors.teal,
            ),
            _KpiCard(
              label: 'Missed',
              value: _kpis.missed.toString(),
              color: Colors.orange.shade800,
            ),
            _KpiCard(
              label: 'Published Results',
              value: _kpis.publishedResults.toString(),
              color: Colors.green.shade700,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAvailableQuizzesTab() {
    final now = DateTime.now();
    final visibleQuizzes =
        _availableQuizzes.where((q) => !_isQuizExpired(q, now)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (visibleQuizzes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'No active or upcoming quizzes assigned right now.',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          )
        else
          ...visibleQuizzes.map((quiz) {
            final isUpcoming = _isQuizUpcoming(quiz, now);
            final canStart = _canStartQuizNow(quiz, now);

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            quiz.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Chip(label: Text(_displayQuizStatus(quiz, now))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      quiz.course,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Prof. ${quiz.professorName}',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${quiz.questionCount} Questions • ${quiz.durationMinutes} mins',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.access_time,
                              size: 16,
                              color: Color(0xFF3F51B5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatScheduleDateLine(quiz),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (_formatScheduleTimeRangeLine(quiz)
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatScheduleTimeRangeLine(quiz),
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatDueLabel(quiz),
                            softWrap: false,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isUpcoming
                            ? 'This quiz has not started yet. The Start Quiz button will unlock during the scheduled window.'
                            : 'Once you start, a timer runs continuously and proctoring/anti-cheat rules apply.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: canStart
                            ? () => _openQuizByToken(
                                  quiz.token,
                                  fallbackTitle: quiz.title,
                                )
                            : null,
                        icon: Icon(
                          canStart ? Icons.play_arrow : Icons.schedule,
                        ),
                        label: Text(
                          canStart
                              ? 'Start Quiz'
                              : 'Upcoming (Starts in Window)',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final items = _filteredHistory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: _historyFilter == 'all',
              onSelected: (_) => setState(() => _historyFilter = 'all'),
            ),
            ChoiceChip(
              label: const Text('Completed'),
              selected: _historyFilter == 'completed',
              onSelected: (_) => setState(() => _historyFilter = 'completed'),
            ),
            ChoiceChip(
              label: const Text('Missed'),
              selected: _historyFilter == 'missed',
              onSelected: (_) => setState(() => _historyFilter = 'missed'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text('No quiz history found for this filter.')),
          )
        else
          ...items.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${item.course} • Prof: ${item.professorName}\nStatus: ${item.status.toUpperCase()}${item.score != null ? ' (Score: ${item.score})' : ''}',
                ),
                isThreeLine: true,
                trailing: item.isPublished && item.attemptId.isNotEmpty
                    ? FilledButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => StudentResultScreen(
                                attemptId: item.attemptId,
                                authToken: widget.authToken,
                                cookieHeader: widget.cookieHeader,
                              ),
                            ),
                          );
                        },
                        child: const Text('Result'),
                      )
                    : Chip(label: Text(item.status.toUpperCase())),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPublishedResultsTab() {
    final published = _publishedResults;
    if (published.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: Text('No published results available yet.')),
      );
    }

    return Column(
      children: published.map((item) {
        final denom = (item.totalMarks != null && item.totalMarks! > 0)
            ? item.totalMarks!.toStringAsFixed(1)
            : 'N/A';
        final scoreText =
            item.score != null ? item.score!.toStringAsFixed(1) : '0.0';
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const Icon(Icons.emoji_events, color: Color(0xFF3F51B5)),
            title: Text(
              item.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${item.course} • Score: $scoreText / $denom'),
            trailing: const Icon(Icons.chevron_right),
            onTap: item.attemptId.isEmpty
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StudentResultScreen(
                          attemptId: item.attemptId,
                          authToken: widget.authToken,
                          cookieHeader: widget.cookieHeader,
                        ),
                      ),
                    );
                  },
          ),
        );
      }).toList(),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}