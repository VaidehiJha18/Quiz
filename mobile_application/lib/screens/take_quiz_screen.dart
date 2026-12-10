//vaidehi
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/student_quiz_models.dart';
import '../services/auth_service.dart';
import '../services/proctor_face_service.dart';
import '../services/quiz_engine_service.dart';
import '../services/quiz_sync_manager.dart';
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
  static const EventChannel _proctorEventChannel =
      EventChannel('exam_proctor/events');
  static const MethodChannel _proctorControlChannel =
      MethodChannel('exam_proctor/control');

  late final QuizEngineService _engineService;
  late final QuizSyncManager _syncManager;
  final ProctorFaceService _proctorFaceService = ProctorFaceService();
  StreamSubscription<dynamic>? _proctorEventSubscription;

  bool _initializingSession = true;
  String? _sessionError;
  QuizSessionPayload? _session;

  String _deviceId = '';

  bool _faceVerified = false;
  bool _isVerifyingFace = false;
  String? _faceStatusMessage;

  bool _dndAccessGranted = false;
  bool _iosGuidedAccessOn = false;
  Timer? _iosLockCheckTimer;

  bool _quizStarted = false;
  bool _submitting = false;
  bool _submitted = false;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isProcessingFrame = false;
  DateTime _lastFrameCheckAt = DateTime.fromMillisecondsSinceEpoch(0);

  int _currentIndex = 0;
  final Set<String> _visitedQuestionIds = {};
  final Set<String> _markedForReviewIds = {};

  int _remainingSeconds = 600;
  int _elapsedSeconds = 0;
  Timer? _countdownTimer;

  int _violationCount = 0;
  final List<JsonMap> _violations = [];
  DateTime? _lastViolationAt;
  String _lastViolationType = '';

  void _onSyncStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engineService = QuizEngineService(
      authToken: widget.authToken,
      cookieHeader: widget.cookieHeader,
    );
    _syncManager = QuizSyncManager(
      quizToken: widget.token,
      authToken: widget.authToken,
      cookieHeader: widget.cookieHeader,
    );
    _syncManager.addListener(_onSyncStateChanged);
    _refreshSilencePermission();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _iosLockCheckTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _refreshSilencePermission(),
      );
    }
    _initSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _iosLockCheckTimer?.cancel();
    _syncManager.removeListener(_onSyncStateChanged);
    _syncManager.dispose();
    _proctorEventSubscription?.cancel();
    _countdownTimer?.cancel();
    _exitStrictExamMode();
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

  Future<void> _refreshSilencePermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final dndOk = await _proctorControlChannel
                .invokeMethod<bool>('isDndAccessEnabled') ??
            false;
        if (mounted) {
          setState(() => _dndAccessGranted = dndOk);
        }
      } catch (_) {}
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final guidedOn = await _proctorControlChannel
                .invokeMethod<bool>('isGuidedAccessEnabled') ??
            false;
        if (mounted && _iosGuidedAccessOn != guidedOn) {
          setState(() => _iosGuidedAccessOn = guidedOn);
        }
      } catch (_) {}
    }
  }

  Future<void> _openDndSettings() async {
    try {
      await _proctorControlChannel.invokeMethod('openDndAccessSettings');
    } catch (_) {}
  }

  Future<void> _enterStrictExamMode() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [],
      );
      await _proctorControlChannel.invokeMethod('enterExamLockdown');
    } catch (_) {}
  }

  Future<void> _exitStrictExamMode() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
        overlays: SystemUiOverlay.values,
      );
      await _proctorControlChannel.invokeMethod('exitExamLockdown');
    } catch (_) {}
  }

  void _startNativeProctorStream() {
    _proctorEventSubscription?.cancel();
    try {
      _proctorEventSubscription =
          _proctorEventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (!_quizStarted || _submitted || _submitting) return;
          if (event is Map) {
            final type = (event['type'] ?? '').toString();
            switch (type) {
              case 'split_screen':
                _recordViolation(
                  type: 'split_screen_detected',
                  title: 'Split-Screen Detected',
                  message:
                      'Split-screen / multi-window mode is strictly prohibited during the exam.',
                );
                break;
              case 'screenshot_attempt':
                _recordViolation(
                  type: 'screenshot_attempt',
                  title: 'Screenshot / Screen Record Attempted',
                  message:
                      'Screenshots and screen recordings are prohibited and logged as a violation.',
                );
                break;
              case 'notification_shade_or_overlay':
                _recordViolation(
                  type: 'notification_shade_pulled',
                  title: 'Notification Bar / Overlay Opened',
                  message:
                      'Pulling down the notification bar, tapping a banner, or opening an overlay is prohibited.',
                );
                break;
              case 'guided_access_exited':
                _recordViolation(
                  type: 'guided_access_exited',
                  title: 'Guided Access Disabled',
                  message:
                      'Guided Access lockdown was turned off during the exam.',
                );
                break;
            }
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!_quizStarted || _submitted || _submitting) return;
    _checkSplitScreenResize();
  }

  Future<void> _checkSplitScreenResize() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final inSplit =
          await _proctorControlChannel.invokeMethod<bool>('isInSplitScreen') ??
              false;
      if (inSplit && mounted && _quizStarted && !_submitted && !_submitting) {
        _recordViolation(
          type: 'split_screen_detected',
          title: 'Split-Screen Detected',
          message:
              'Split-screen / multi-window mode was detected. Return to full screen immediately.',
        );
      }
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshSilencePermission();
      Future.delayed(
        const Duration(milliseconds: 500),
        _refreshSilencePermission,
      );
      if (_quizStarted && !_submitted && !_submitting) {
        _enterStrictExamMode();
        _syncManager.flushWindow();
      }
      return;
    }

    if (!_quizStarted || _submitted || _submitting) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _recordViolation(
        type: 'app_switched_or_minimized',
        title: 'App Switched / Minimized',
        message: 'You switched to another app or minimized the exam screen.',
      );
    } else if (state == AppLifecycleState.inactive) {
      _recordViolation(
        type: 'notification_shade_pulled',
        title: 'Notification Bar / Focus Lost',
        message:
            'You pulled down the notification bar, tapped a banner, or interacted outside the exam window.',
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
        text.contains(
            'logged out because this account logged in on another device') ||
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
      await _syncManager.initialize();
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

  // Future<void> _verifyFaceAndEnableCamera() async {
  //   if (_isVerifyingFace) return;

  //   setState(() {
  //     _isVerifyingFace = true;
  //     _faceVerified = false;
  //     _faceStatusMessage = 'Starting camera and checking your face...';
  //   });

  //   try {
  //     final cameras = await availableCameras();
  //     if (cameras.isNotEmpty) {
  //       final frontCam = cameras.firstWhere(
  //         (c) => c.lensDirection == CameraLensDirection.front,
  //         orElse: () => cameras.first,
  //       );

  //       final oldController = _cameraController;
  //       _cameraController = null;
  //       if (oldController != null) {
  //         if (oldController.value.isStreamingImages) {
  //           await oldController.stopImageStream().catchError((_) {});
  //         }
  //         await oldController.dispose();
  //       }

  //       final controller = CameraController(
  //         frontCam,
  //         ResolutionPreset.medium,
  //         enableAudio: false,
  //       );
  //       await controller.initialize();
  //       if (!mounted) {
  //         await controller.dispose();
  //         return;
  //       }

  //       setState(() {
  //         _cameraController = controller;
  //         _cameraReady = true;
  //       });

  //       _proctorFaceService.resetStreaks();
  //       final completer = Completer<String?>();

  //       await controller.startImageStream((CameraImage image) async {
  //         if (completer.isCompleted || _isProcessingFrame) return;
  //         _isProcessingFrame = true;
  //         try {
  //           final issueMsg = await _proctorFaceService.verifySingleFaceReady(
  //             image,
  //             frontCam,
  //             controller.value.deviceOrientation,
  //           );
  //           if (issueMsg == null) {
  //             if (!completer.isCompleted) completer.complete(null);
  //           } else if (mounted && !completer.isCompleted) {
  //             setState(() => _faceStatusMessage = issueMsg);
  //           }
  //         } catch (e) {
  //           if (!completer.isCompleted) {
  //             completer.complete('Face check error: $e');
  //           }
  //         } finally {
  //           _isProcessingFrame = false;
  //         }
  //       });

  //       final errorMsg = await completer.future.timeout(
  //         const Duration(seconds: 8),
  //         onTimeout: () =>
  //             _faceStatusMessage ??
  //             'Could not verify face. Please look straight at the camera.',
  //       );

  //       if (controller.value.isStreamingImages) {
  //         await controller.stopImageStream().catchError((_) {});
  //       }

  //       if (!mounted) return;
  //       if (errorMsg == null) {
  //         setState(() {
  //           _faceVerified = true;
  //           _isVerifyingFace = false;
  //           _faceStatusMessage = 'Face verified. You may start the quiz.';
  //         });
  //       } else {
  //         setState(() {
  //           _faceVerified = false;
  //           _isVerifyingFace = false;
  //           _faceStatusMessage = errorMsg;
  //         });
  //       }
  //       return;
  //     }
  //   } catch (e) {
  //     if (!mounted) return;
  //     setState(() {
  //       _cameraReady = false;
  //       _faceVerified = false;
  //       _isVerifyingFace = false;
  //       _faceStatusMessage = 'Camera initialization failed: $e';
  //     });
  //     return;
  //   }

  //   if (!mounted) return;
  //   setState(() {
  //     _cameraReady = false;
  //     _faceVerified = false;
  //     _isVerifyingFace = false;
  //     _faceStatusMessage = 'No camera detected on this device.';
  //   });
  // }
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
              title: 'No Face Detected',
              message:
                  'Your face is not visible in the camera frame. Stay centered in front of the camera.',
            );
            break;
          case ProctorIssue.multipleFaces:
            await _recordViolation(
              type: 'multiple_faces_detected',
              title: 'Multiple Faces Detected',
              message:
                  'More than one person was detected in the camera frame. Only the candidate is allowed.',
            );
            break;
          case ProctorIssue.lookingAway:
            await _recordViolation(
              type: 'looking_away',
              title: 'Looking Away From Screen',
              message:
                  'You looked away from the exam screen. Keep your eyes focused on the test.',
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

    await _refreshSilencePermission();
    if (!mounted) return;
    if (defaultTargetPlatform == TargetPlatform.android && !_dndAccessGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please allow Step 1 (Auto-Silence Notifications) before starting the quiz.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (!_iosGuidedAccessOn) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please turn on Guided Access (triple-click side button) before starting.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final capturing = await _proctorControlChannel
              .invokeMethod<bool>('isScreenCaptured') ??
          false;
      if (capturing && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Stop screen recording or AirPlay mirroring before starting the quiz.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    await _enterStrictExamMode();
    _startNativeProctorStream();
    _syncManager.startBackgroundSync();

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
    required String title,
    required String message,
  }) async {
    if (_submitted || _submitting || _session == null) return;

    final now = DateTime.now();
    if (_lastViolationAt != null &&
        _lastViolationType == type &&
        now.difference(_lastViolationAt!).inMilliseconds < 2500) {
      return;
    }
    _lastViolationAt = now;
    _lastViolationType = type;

    final snapshot = await _captureSnapshotBase64();
    final nextCount = _violationCount + 1;

    _violations.add({
      'type': type,
      'title': title,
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
          icon: const Icon(Icons.warning_amber_rounded,
              color: Colors.red, size: 36),
          title: Text(
            title,
            style: const TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            '$message\n\nStrike $nextCount / ${_session!.maxViolations}. '
            'Reaching ${_session!.maxViolations} violations will auto-submit your quiz.',
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _enterStrictExamMode();
              },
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
    _proctorEventSubscription?.cancel();
    _countdownTimer?.cancel();
    await _exitStrictExamMode();
    if (_cameraController?.value.isStreamingImages == true) {
      await _cameraController!.stopImageStream().catchError((_) {});
    }

    try {
      // Flush any unsynced answers left in the sliding window first
      await _syncManager.flushWindow();

      final result = await _engineService.submitQuizAttempt(
        token: _session!.token,
        studentId: widget.studentId,
        answers: _syncManager.answers,
        autoSubmitted: autoSubmitted,
        submissionReason: reason,
        durationSeconds: _elapsedSeconds,
        violations: _violations,
      );

      await _syncManager.clearLocalDraft();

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
    if (_syncManager.answers.containsKey(q.id)) return Colors.green.shade600;
    if (_visitedQuestionIds.contains(q.id) || index == _currentIndex) {
      return Colors.red.shade400;
    }
    return Colors.grey.shade300;
  }

  /// Completely invisible while online; only appears if network drops.
  Widget _buildSyncStatusPill() {
    if (_syncManager.syncStatus != 'offline') {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.red.shade700,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Offline (${_syncManager.pendingCount})',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildNormalCameraPreview({
    double? width,
    double? height,
    double borderRadius = 10,
    BoxFit fit = BoxFit.cover,
  }) {
    final controller = _cameraController;
    if (!_cameraReady || controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }

    final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
    final rawRatio = controller.value.aspectRatio;
    final previewAspectRatio =
        isPortrait && rawRatio > 1 ? (1 / rawRatio) : rawRatio;

    final previewSize = controller.value.previewSize;
    final childWidth = previewSize == null
        ? 100.0
        : (isPortrait ? previewSize.height : previewSize.width);
    final childHeight = previewSize == null
        ? 100.0
        : (isPortrait ? previewSize.width : previewSize.height);

    final Widget child = width != null && height != null
        ? SizedBox(
            width: width,
            height: height,
            child: FittedBox(
              fit: fit,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: childWidth,
                height: childHeight,
                child: CameraPreview(controller),
              ),
            ),
          )
        : AspectRatio(
            aspectRatio: previewAspectRatio,
            child: CameraPreview(controller),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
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
            title: 'Back Navigation Blocked',
            message: 'Attempted to leave the active exam screen.',
          );
        }
      },
      child: _buildActiveExam(_session!),
    );
  }

  Widget _buildStepCard({
    required int stepNumber,
    required String title,
    required String subtitle,
    required bool isDone,
    required String buttonLabel,
    required VoidCallback? onPressed,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDone ? Colors.green.shade50 : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDone ? Colors.green.shade300 : Colors.grey.shade300,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isDone ? Colors.green : const Color(0xFF3F51B5),
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '$stepNumber',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDone ? Colors.green.shade900 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                if (!isDone) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 35,
                    child: OutlinedButton(
                      onPressed: onPressed,
                      child: Text(
                        buttonLabel,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockdownLobby(QuizSessionPayload session) {
    final mins = (session.durationSeconds / 60).ceil();
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final silenceReady = isAndroid ? _dndAccessGranted : _iosGuidedAccessOn;
    final canStart = _faceVerified && !_isVerifyingFace && silenceReady;

    return Scaffold(
      appBar: AppBar(
        title: Text(session.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Re-check Status',
            onPressed: _refreshSilencePermission,
          ),
        ],
      ),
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
                        'EXAM SECURITY RULES',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '• True full-screen mode starts when you press Start Quiz; all notifications are silenced until you submit and restored automatically afterward.',
                      ),
                      const Text(
                        '• Screenshots, split-screen, app switching, or pulling the top bar logs a violation.',
                      ),
                      Text(
                        '• Reaching ${session.maxViolations} violations auto-submits immediately.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'PREPARE YOUR DEVICE (2 STEPS):',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 10),
                if (isAndroid)
                  _buildStepCard(
                    stepNumber: 1,
                    title: _dndAccessGranted
                        ? 'Auto-Silence Notifications Ready'
                        : 'Enable Auto-Silence During Exam',
                    subtitle: _dndAccessGranted
                        ? 'Notifications will automatically turn OFF when Start Quiz is pressed and return to normal after submission.'
                        : 'Tap below → select "mobile_application" → allow Do Not Disturb so the app can silence notifications during the quiz and restore them afterward.',
                    isDone: _dndAccessGranted,
                    buttonLabel: 'Enable Auto-Silence Permission',
                    onPressed: _openDndSettings,
                  )
                else
                  _buildStepCard(
                    stepNumber: 1,
                    title: _iosGuidedAccessOn
                        ? 'Guided Access Active (Notifications Blocked)'
                        : 'Enable iPhone Guided Access (Required)',
                    subtitle: _iosGuidedAccessOn
                        ? 'Verified ON: incoming WhatsApp/SMS notifications, Control Center, and app switching are locked.'
                        : '1. Open iPhone Settings → Accessibility → Guided Access and turn it ON.\n'
                            '2. Return here and triple-click the Side Button (or Home Button) → tap Start. This box turns green automatically.',
                    isDone: _iosGuidedAccessOn,
                    buttonLabel: 'Open iPhone Settings',
                    onPressed: () async {
                      try {
                        await _proctorControlChannel
                            .invokeMethod('openIosAccessibilitySettings');
                      } catch (_) {}
                    },
                  ),
                _buildStepCard(
                  stepNumber: 2,
                  title: _faceVerified
                      ? 'Face & Camera Verified'
                      : 'Verify Face & Enable Camera',
                  subtitle: _faceStatusMessage ??
                      'Look straight at the front camera in good lighting.',
                  isDone: _faceVerified,
                  buttonLabel: _isVerifyingFace
                      ? 'Checking Face...'
                      : 'Verify Face & Camera',
                  onPressed:
                      _isVerifyingFace ? null : _verifyFaceAndEnableCamera,
                ),
                if (_cameraReady && _cameraController != null) ...[
                  const SizedBox(height: 6),
                  _buildNormalCameraPreview(borderRadius: 10),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: canStart ? _beginExam : null,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(
                    canStart
                        ? 'Start Quiz (Full-Screen & Silence ON)'
                        : 'Complete Both Steps Above to Start Quiz',
                  ),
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
    final currentSelection = _syncManager.answers[question.id];
    final isMarked = _markedForReviewIds.contains(question.id);

    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      removeBottom: true,
      child: Scaffold(
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              color: const Color(0xFF3F51B5),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_syncManager.answers.length} / ${session.questions.length} Answered • Strikes: $_violationCount/${session.maxViolations}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildSyncStatusPill(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color:
                          _remainingSeconds <= 60 ? Colors.red : Colors.white24,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _formattedTimer,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 54,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                            _syncManager.selectAnswer(question.id, val);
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
                              _visitedQuestionIds
                                  .add(session.questions[prev].id);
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
                    _buildNormalCameraPreview(
                      width: 64,
                      height: 48,
                      borderRadius: 8,
                      fit: BoxFit.cover,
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