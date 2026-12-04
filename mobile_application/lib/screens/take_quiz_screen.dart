import 'dart:async';
import 'package:flutter/material.dart';
import '../services/quiz_engine_service.dart';
import 'student_result_screen.dart';

class TakeQuizScreen extends StatefulWidget {
  final String quizToken;
  final String fallbackTitle;
  final int fallbackTimeLimit;

  const TakeQuizScreen({
    super.key,
    required this.quizToken,
    required this.fallbackTitle,
    required this.fallbackTimeLimit,
  });

  @override
  State<TakeQuizScreen> createState() => _TakeQuizScreenState();
}

class _TakeQuizScreenState extends State<TakeQuizScreen>
    with WidgetsBindingObserver {
  final _engineService = QuizEngineService();

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _hasSubmitted = false;
  String? _error;

  QuizSessionData? _session;
  int _currentIndex = 0;

  // Stores selected answers as {"questionId": optionId}
  final dynamic _selectedAnswers = {};

  // Countdown timer state
  Timer? _timer;
  int _secondsRemaining = 0;

  // Anti-cheat state (3 violations = auto-submit)
  static const int _maxViolations = 3;
  int _violationCount = 0;
  DateTime? _lastViolationTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initQuizSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initQuizSession() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final res = await _engineService.startQuiz(
      widget.quizToken,
      widget.fallbackTimeLimit,
    );

    if (!mounted) return;

    if (res.session != null) {
      setState(() {
        _isLoading = false;
        _session = res.session;
        _secondsRemaining = res.session!.timeLimitMinutes * 60;
      });
      _startCountdown();
    } else {
      setState(() {
        _isLoading = false;
        _error = res.error ?? 'Unable to load quiz.';
      });
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _hasSubmitted) {
        timer.cancel();
        return;
      }

      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
        _submitQuiz(isAutoSubmit: true, reason: 'Time expired');
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  // Android Anti-Cheat: Detects minimizing, app switching, or split-screen
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isLoading || _hasSubmitted || _isSubmitting || _session == null) {
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final now = DateTime.now();
      // 3-second cooldown prevents a single Home press from double-counting
      if (_lastViolationTime != null &&
          now.difference(_lastViolationTime!).inSeconds < 3) {
        return;
      }
      _lastViolationTime = now;
      _handleViolation();
    }
  }

  Future<void> _handleViolation() async {
    final nextCount = _violationCount + 1;
    setState(() => _violationCount = nextCount);

    final forceSubmit = await _engineService.logViolation(
      attemptId: _session!.attemptId,
      quizToken: widget.quizToken,
      violationType: 'app_switch_or_background',
      count: nextCount,
    );

    if (!mounted || _hasSubmitted) return;

    if (forceSubmit || nextCount >= _maxViolations) {
      _submitQuiz(
        isAutoSubmit: true,
        reason: 'Maximum anti-cheat violations reached ($nextCount/$_maxViolations)',
      );
    } else {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red),
              SizedBox(width: 8),
              Text('Anti-Cheat Warning'),
            ],
          ),
          content: Text(
            'Leaving or minimizing the quiz screen is prohibited.\n\n'
            'Violation $nextCount of $_maxViolations recorded.\n'
            'Your quiz will automatically submit on violation $_maxViolations.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
              ),
              child: const Text('Resume Quiz'),
            ),
          ],
        ),
      );
    }
  }

  String _formatClock(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _confirmManualSubmit() async {
    if (_session == null) return;
    final totalQs = _session!.questions.length;
    final answeredCount = _selectedAnswers.length;
    final unanswered = totalQs - answeredCount;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit Quiz?'),
        content: Text(
          'Answered: $answeredCount of $totalQs questions\n'
          '${unanswered > 0 ? "Unanswered: $unanswered question(s)\n\n" : "\n"}'
          'Once submitted, you cannot change your answers.',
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
            child: const Text('Submit Now'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _submitQuiz(isAutoSubmit: false);
    }
  }

  Future<void> _submitQuiz({
    required bool isAutoSubmit,
    String? reason,
  }) async {
    if (_isSubmitting || _hasSubmitted || _session == null) return;

    setState(() => _isSubmitting = true);
    _timer?.cancel();

    final res = await _engineService.submitQuiz(
      attemptId: _session!.attemptId,
      quizToken: widget.quizToken,
      answers: _selectedAnswers,
      isAutoSubmit: isAutoSubmit,
      violationsCount: _violationCount,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.success) {
      setState(() => _hasSubmitted = true);
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(isAutoSubmit ? 'Quiz Auto-Submitted' : 'Quiz Submitted'),
          content: Text(
            '${reason != null ? "Reason: $reason\n\n" : ""}'
            '${res.message}',
          ),
          actions: [
            if (res.isPublished && res.attemptId != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudentResultScreen(
                        attemptId: res.attemptId!,
                        quizTitle: _session!.quizTitle,
                      ),
                    ),
                  );
                },
                child: const Text('View Result'),
              ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
              ),
              child: const Text('Back to Portal'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLowTime = _secondsRemaining <= 60;

    return PopScope(
      canPop: _hasSubmitted || _error != null,
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: AppBar(
          automaticallyImplyLeading: _error != null,
          title: Text(
            _session?.quizTitle ?? widget.fallbackTitle,
            style: const TextStyle(fontSize: 16),
          ),
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          actions: [
            if (_session != null && !_isLoading)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isLowTime ? Colors.red : Colors.white24,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer, size: 16, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      _formatClock(_secondsRemaining),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline,
                              size: 56, color: Colors.red),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Back to Quizzes'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _buildExamBody(),
      ),
    );
  }

  Widget _buildExamBody() {
    final questions = _session!.questions;
    final currentQ = questions[_currentIndex];
    final selectedOptId = _selectedAnswers[currentQ.id.toString()];

    return Column(
      children: [
        // Anti-Cheat Status Strip
        Container(
          width: double.infinity,
          color: _violationCount > 0 ? Colors.red.shade50 : Colors.indigo.shade50,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Answered: ${_selectedAnswers.length} / ${questions.length}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Violations: $_violationCount / $_maxViolations',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: _violationCount > 0 ? Colors.red : Colors.indigo,
                ),
              ),
            ],
          ),
        ),

        // Horizontal Question Number Strip
        SizedBox(
          height: 52,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: questions.length,
            itemBuilder: (context, idx) {
              final qId = questions[idx].id.toString();
              final isAnswered = _selectedAnswers[qId] != null;
              final isCurrent = idx == _currentIndex;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => setState(() => _currentIndex = idx),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? Colors.indigo
                          : (isAnswered ? Colors.green.shade100 : Colors.white),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isCurrent
                            ? Colors.indigo
                            : (isAnswered ? Colors.green : Colors.grey.shade400),
                      ),
                    ),
                    child: Text(
                      '${idx + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isCurrent
                            ? Colors.white
                            : (isAnswered ? Colors.green.shade900 : Colors.black87),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Active Question Card & Selectable Options
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Question ${_currentIndex + 1} of ${questions.length}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.indigo,
                            ),
                          ),
                          Chip(
                            label: Text(
                              '${currentQ.marks} ${currentQ.marks == 1 ? "Mark" : "Marks"}',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        currentQ.questionTxt,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              ...currentQ.options.map((opt) {
                final isSelected = selectedOptId == opt.id;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  color: isSelected ? Colors.indigo.shade50 : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected ? Colors.indigo : Colors.grey.shade300,
                      width: isSelected ? 1.8 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() {
                        _selectedAnswers[currentQ.id.toString()] = opt.id;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: isSelected ? Colors.indigo : Colors.grey,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              opt.text,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // Bottom Navigation & Submit Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 6,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              if (_currentIndex > 0)
                OutlinedButton.icon(
                  onPressed: () => setState(() => _currentIndex--),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Prev'),
                )
              else
                const SizedBox.shrink(),
              const Spacer(),
              if (_currentIndex < questions.length - 1)
                ElevatedButton.icon(
                  onPressed: () => setState(() => _currentIndex++),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text('Next'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                    foregroundColor: Colors.white,
                  ),
                ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _confirmManualSubmit,
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text(_isSubmitting ? 'Submitting...' : 'Submit'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}