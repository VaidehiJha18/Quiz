//vaidehi
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/student_quiz_models.dart';
import '../services/auth_service.dart';
import '../services/proctor_face_service.dart';
import '../services/quiz_engine_service.dart';
import 'login_screen.dart';
import 'student_result_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class TakeQuizScreen extends StatefulWidget {
  final String token;
  final String studentId;
  final String? authToken;
  final String? cookieHeader;
  final String? fallbackTitle;

  const TakeQuizScreen({
    super.key,
    required this.token,
    required this.studentId,
    this.authToken,
    this.cookieHeader,
    this.fallbackTitle,
  });

  @override
  State<TakeQuizScreen> createState() => _TakeQuizScreenState();
}

class _TakeQuizScreenState extends State<TakeQuizScreen>
    with WidgetsBindingObserver {
  late final QuizEngineService _engineService;
  final ProctorFaceService _proctorFaceService = ProctorFaceService();

  bool _initializingSession = true;
  String? _sessionError;
  QuizSessionPayload? _session;

  String _deviceId = '';

  bool _faceVerified = false;
  bool _isVerifyingFace = false;
  String? _faceStatusMessage;
  bool _quizStarted = false;
  bool _submitting = false;
  bool _submitted = false;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isProcessingFrame = false;
  DateTime _lastFrameCheckAt = DateTime.fromMillisecondsSinceEpoch(0);

  int _currentIndex = 0;
  final Map<String, String> _selectedAnswers = {}; // questionId -> optionId
  final Set<String> _visitedQuestionIds = {};
  final Set<String> _markedForReviewIds = {};

  int _remainingSeconds = 600;
  int _elapsedSeconds = 0;
  Timer? _countdownTimer;

  int _violationCount = 0;
  final List<JsonMap> _violations = [];
  DateTime? _lastViolationAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engineService = QuizEngineService(
      authToken: widget.authToken,
      cookieHeader: widget.cookieHeader,
    );
    _initSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    final cam = _cameraController;
    if (cam != null) {
      if (cam.value.isStreamingImages) {
        cam.stopImageStream().catchError((_) {});
      }
      cam.dispose();
    }
    _proctorFaceService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_quizStarted || _submitted || _submitting) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _recordViolation(
        type: 'app_background_or_switch',
        message: 'Switched apps, minimized screen, or lost focus',
      );
    }
  }

  Future<String> _getOrCreateDeviceId() async {
    const key = 'student_device_id';
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(key);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rng = Random.secure();
    final generated =
        '${DateTime.now().millisecondsSinceEpoch}-${rng.nextInt(1 << 32).toRadixString(16)}-${rng.nextInt(1 << 32).toRadixString(16)}';
    await prefs.setString(key, generated);
    return generated;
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
    _countdownTimer?.cancel();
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

  Future<void> _initSession() async {
    setState(() {
      _initializingSession = true;
      _sessionError = null;
    });

    try {
      final deviceId = await _getOrCreateDeviceId();
      final payload = await _engineService.startQuizSession(
        token: widget.token,
        studentId: widget.studentId,
      );
      if (!mounted) return;
      setState(() {
        _deviceId = deviceId;
        _session = payload;
        _remainingSeconds = payload.durationSeconds;
        _initializingSession = false;
      });
    } catch (e) {
      if (_isSessionReplacedError(e)) {
        await _forceLogoutDueToOtherDevice();
        return;
      }
      if (!mounted) return;
      setState(() {
        _sessionError = e.toString().replaceFirst('Exception: ', '');
        _initializingSession = false;
      });
    }
  }

  Future<void> _verifyFaceAndEnableCamera() async {
    if (_isVerifyingFace) return;

    setState(() {
      _isVerifyingFace = true;
      _faceVerified = false;
      _faceStatusMessage = 'Starting camera and checking your face...';
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isNotEmpty) {
        final frontCam = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        );

        final oldController = _cameraController;
        _cameraController = null;
        if (oldController != null) {
          if (oldController.value.isStreamingImages) {
            await oldController.stopImageStream().catchError((_) {});
          }
          await oldController.dispose();
        }

        final controller = CameraController(
          frontCam,
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }

        setState(() {
          _cameraController = controller;
          _cameraReady = true;
        });

        _proctorFaceService.resetStreaks();
        final completer = Completer<String?>();

        await controller.startImageStream((CameraImage image) async {
          if (completer.isCompleted || _isProcessingFrame) return;
          _isProcessingFrame = true;
          try {
            final issueMsg = await _proctorFaceService.verifySingleFaceReady(
              image,
              frontCam,
              controller.value.deviceOrientation,
            );
            if (issueMsg == null) {
              if (!completer.isCompleted) completer.complete(null);
            } else if (mounted && !completer.isCompleted) {
              setState(() => _faceStatusMessage = issueMsg);
            }
          } catch (e) {
            if (!completer.isCompleted) {
              completer.complete('Face check error: $e');
            }
          } finally {
            _isProcessingFrame = false;
          }
        });

        final errorMsg = await completer.future.timeout(
          const Duration(seconds: 8),
          onTimeout: () =>
              _faceStatusMessage ??
              'Could not verify face. Please look straight at the camera.',
        );

        if (controller.value.isStreamingImages) {
          await controller.stopImageStream().catchError((_) {});
        }

        if (!mounted) return;
        if (errorMsg == null) {
          setState(() {
            _faceVerified = true;
            _isVerifyingFace = false;
            _faceStatusMessage = 'Face verified. You may start the quiz.';
          });
        } else {
          setState(() {
            _faceVerified = false;
            _isVerifyingFace = false;
            _faceStatusMessage = errorMsg;
          });
        }
        return;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraReady = false;
        _faceVerified = false;
        _isVerifyingFace = false;
        _faceStatusMessage = 'Camera initialization failed: $e';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _cameraReady = false;
      _faceVerified = false;
      _isVerifyingFace = false;
      _faceStatusMessage = 'No camera detected on this device.';
    });
  }

  Future<void> _startLiveFaceStream() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isStreamingImages) return;

    _proctorFaceService.resetStreaks();
    final camera = controller.description;

    await controller.startImageStream((CameraImage image) async {
      if (!_quizStarted || _submitted || _submitting || _isProcessingFrame) {
        return;
      }

      final now = DateTime.now();
      if (now.difference(_lastFrameCheckAt).inMilliseconds < 800) return;
      _lastFrameCheckAt = now;

      _isProcessingFrame = true;
      try {
        final issue = await _proctorFaceService.evaluateLiveFrame(
          image,
          camera,
          controller.value.deviceOrientation,
        );
        if (!mounted || !_quizStarted || _submitted || _submitting) return;

        switch (issue) {
          case ProctorIssue.noFace:
            await _recordViolation(
              type: 'no_face_detected',
              message: 'No face detected in camera frame',
            );
            break;
          case ProctorIssue.multipleFaces:
            await _recordViolation(
              type: 'multiple_faces_detected',
              message: 'Multiple faces detected in camera frame',
            );
            break;
          case ProctorIssue.lookingAway:
            await _recordViolation(
              type: 'looking_away',
              message: 'Candidate looking away from screen',
            );
            break;
          case ProctorIssue.none:
            break;
        }
      } finally {
        _isProcessingFrame = false;
      }
    });
  }

  Future<void> _beginExam() async {
    final session = _session;
    if (session == null || session.questions.isEmpty || !_faceVerified) return;

    setState(() {
      _quizStarted = true;
      _visitedQuestionIds.add(session.questions.first.id);
    });

    await _startLiveFaceStream();

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _elapsedSeconds += 1;
        });
        _submitAttempt(autoSubmitted: true, reason: 'time_expired');
      } else {
        setState(() {
          _remainingSeconds -= 1;
          _elapsedSeconds += 1;
        });
      }
    });
  }

  Future<String?> _captureSnapshotBase64() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return null;
    }
    try {
      final wasStreaming = controller.value.isStreamingImages;
      if (wasStreaming) {
        await controller.stopImageStream().catchError((_) {});
      }
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (wasStreaming && _quizStarted && !_submitted && !_submitting) {
        await _startLiveFaceStream();
      }
      return base64Encode(bytes);
    } catch (_) {
      if (_quizStarted && !_submitted && !_submitting) {
        await _startLiveFaceStream();
      }
      return null;
    }
  }

  Future<void> _recordViolation({
    required String type,
    required String message,
  }) async {
    if (_submitted || _submitting || _session == null) return;

    final now = DateTime.now();
    if (_lastViolationAt != null &&
        now.difference(_lastViolationAt!).inMilliseconds < 2500) {
      return;
    }
    _lastViolationAt = now;

    final snapshot = await _captureSnapshotBase64();
    final nextCount = _violationCount + 1;

    _violations.add({
      'type': type,
      'message': message,
      'timestamp': now.toIso8601String(),
      'device_id': _deviceId,
      if (snapshot != null) 'snapshot_base64': snapshot,
    });

    if (!mounted) return;
    setState(() => _violationCount = nextCount);

    if (nextCount >= _session!.maxViolations) {
      await _submitAttempt(
        autoSubmitted: true,
        reason: 'security_violation_max_reached',
      );
      return;
    }

    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Violation Detected'),
          content: Text(
            '$message\n\nStrike $nextCount / ${_session!.maxViolations}. '
            'Reaching ${_session!.maxViolations} violations will auto-submit your quiz.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Acknowledge & Continue'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _submitAttempt({
    required bool autoSubmitted,
    required String reason,
  }) async {
    if (_submitted || _submitting || _session == null) return;

    setState(() => _submitting = true);
    _countdownTimer?.cancel();
    if (_cameraController?.value.isStreamingImages == true) {
      await _cameraController!.stopImageStream().catchError((_) {});
    }

    try {
      final result = await _engineService.submitQuizAttempt(
        token: _session!.token,
        studentId: widget.studentId,
        answers: _selectedAnswers,
        autoSubmitted: autoSubmitted,
        submissionReason: reason,
        durationSeconds: _elapsedSeconds,
        violations: _violations,
      );

      if (!mounted) return;
      setState(() {
        _submitted = true;
        _submitting = false;
      });

      final attemptId = (result['attempt_id'] ?? '').toString();
      if (attemptId.isNotEmpty) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => StudentResultScreen(
              attemptId: attemptId,
              authToken: widget.authToken,
              cookieHeader: widget.cookieHeader,
              justSubmittedMessage: autoSubmitted
                  ? 'Quiz auto-submitted ($reason).'
                  : 'Quiz submitted successfully.',
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              autoSubmitted
                  ? 'Quiz auto-submitted.'
                  : 'Quiz submitted successfully.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (_isSessionReplacedError(e)) {
        await _forceLogoutDueToOtherDevice();
        return;
      }
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error submitting quiz: $e')),
      );
    }
  }

  String get _formattedTimer {
    final mins = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Color _pillColor(QuizQuestion q, int index) {
    if (_markedForReviewIds.contains(q.id)) return Colors.orange;
    if (_selectedAnswers.containsKey(q.id)) return Colors.green.shade600;
    if (_visitedQuestionIds.contains(q.id) || index == _currentIndex) {
      return Colors.red.shade400;
    }
    return Colors.grey.shade300;
  }

  @override
  Widget build(BuildContext context) {
    if (_initializingSession) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.fallbackTitle ?? 'Loading Quiz')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_sessionError != null || _session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.fallbackTitle ?? 'Quiz Error')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _sessionError ?? 'Invalid quiz token or session unavailable.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _initSession,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_quizStarted) {
      return _buildLockdownLobby(_session!);
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _recordViolation(
            type: 'back_navigation_attempt',
            message: 'Attempted to leave active exam screen',
          );
        }
      },
      child: _buildActiveExam(_session!),
    );
  }

  Widget _buildLockdownLobby(QuizSessionPayload session) {
    final mins = (session.durationSeconds / 60).ceil();
    return Scaffold(
      appBar: AppBar(title: Text(session.title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.lock, size: 40, color: Color(0xFF3F51B5)),
                const SizedBox(height: 8),
                Text(
                  session.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _StatPill(
                      label: 'QUESTIONS',
                      value: '${session.questions.length}',
                    ),
                    _StatPill(label: 'DURATION', value: '${mins}m'),
                    _StatPill(
                      label: 'VIOLATIONS',
                      value: '${session.maxViolations}',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LOCKDOWN RULES — READ CAREFULLY',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('• Camera monitoring is active during the quiz.'),
                      const Text(
                        '• Switching apps or minimizing triggers a violation.',
                      ),
                      Text(
                        '• Reaching ${session.maxViolations} violations auto-submits immediately.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_cameraReady && _cameraController != null)
                  SizedBox(
                    height: 160,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: CameraPreview(_cameraController!),
                    ),
                  ),
                if (_faceStatusMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _faceVerified
                          ? '✓ $_faceStatusMessage'
                          : _faceStatusMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _faceVerified ? Colors.green : Colors.orange.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _isVerifyingFace ? null : _verifyFaceAndEnableCamera,
                  icon: const Icon(Icons.videocam),
                  label: Text(
                    _isVerifyingFace
                        ? 'Checking Face...'
                        : (_faceVerified
                            ? 'Re-verify Camera'
                            : 'Verify Face & Enable Camera'),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: (_faceVerified && !_isVerifyingFace)
                      ? _beginExam
                      : null,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start Quiz'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveExam(QuizSessionPayload session) {
    final question = session.questions[_currentIndex];
    final currentSelection = _selectedAnswers[question.id];
    final isMarked = _markedForReviewIds.contains(question.id);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.title, style: const TextStyle(fontSize: 15)),
            Text(
              '${_selectedAnswers.length} / ${session.questions.length} Answered • Strikes: $_violationCount/${session.maxViolations}',
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _remainingSeconds <= 60 ? Colors.red : Colors.white24,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _formattedTimer,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: session.questions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final q = session.questions[idx];
                return InkWell(
                  onTap: () {
                    setState(() {
                      _currentIndex = idx;
                      _visitedQuestionIds.add(q.id);
                    });
                  },
                  child: CircleAvatar(
                    radius: 17,
                    backgroundColor: _pillColor(q, idx),
                    child: Text(
                      '${idx + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(
              spacing: 12,
              children: [
                _LegendDot(color: Colors.green, label: 'Answered'),
                _LegendDot(color: Colors.orange, label: 'Review'),
                _LegendDot(color: Colors.red, label: 'Visited'),
                _LegendDot(color: Colors.grey, label: 'Unvisited'),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Question ${_currentIndex + 1} (${question.marks} mark${question.marks == 1 ? '' : 's'})',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black54,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            if (isMarked) {
                              _markedForReviewIds.remove(question.id);
                            } else {
                              _markedForReviewIds.add(question.id);
                            }
                          });
                        },
                        icon: Icon(
                          isMarked ? Icons.bookmark : Icons.bookmark_border,
                        ),
                        label: Text(isMarked ? 'Marked' : 'Mark for Review'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    question.text,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...question.options.map((opt) {
                    final selected = currentSelection == opt.id;
                    return Card(
                      color: selected ? const Color(0xFFE8EAF6) : null,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: RadioListTile<String>(
                        value: opt.id,
                        groupValue: currentSelection,
                        title: Text(opt.text),
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _selectedAnswers[question.id] = val;
                          });
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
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
                OutlinedButton(
                  onPressed: _currentIndex > 0
                      ? () {
                          final prev = _currentIndex - 1;
                          setState(() {
                            _currentIndex = prev;
                            _visitedQuestionIds.add(session.questions[prev].id);
                          });
                        }
                      : null,
                  child: const Text('Previous'),
                ),
                const SizedBox(width: 8),
                if (_currentIndex < session.questions.length - 1)
                  FilledButton(
                    onPressed: () {
                      final next = _currentIndex + 1;
                      setState(() {
                        _currentIndex = next;
                        _visitedQuestionIds.add(session.questions[next].id);
                      });
                    },
                    child: const Text('Next'),
                  )
                else
                  FilledButton(
                    onPressed: _submitting
                        ? null
                        : () => _submitAttempt(
                            autoSubmitted: false,
                            reason: 'user_manual',
                          ),
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Submit Quiz'),
                  ),
                const Spacer(),
                if (_cameraReady && _cameraController != null)
                  SizedBox(
                    width: 64,
                    height: 48,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CameraPreview(_cameraController!),
                    ),
                  )
                else
                  const Chip(
                    avatar: Icon(Icons.shield, size: 16),
                    label: Text('PROCTOR', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;

  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 5, backgroundColor: color),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}