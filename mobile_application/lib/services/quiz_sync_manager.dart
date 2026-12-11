import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

class QuizSyncManager extends ChangeNotifier {
  static const int _windowBatchThreshold = 3; // Flush immediately after 3 unsaved taps
  static const Duration _syncInterval = Duration(seconds: 5);

  final String quizToken;
  final String? authToken;
  final String? cookieHeader;

  Map<String, String> _answers = {};
  final Map<String, String> _pendingWindow = {};

  String _syncStatus = 'idle'; // 'idle' | 'syncing' | 'saved' | 'offline'
  bool _isFlushing = false;
  Timer? _syncTimer;

  QuizSyncManager({
    required this.quizToken,
    this.authToken,
    this.cookieHeader,
  });

  Map<String, String> get answers => Map.unmodifiable(_answers);
  String get syncStatus => _syncStatus;
  int get pendingCount => _pendingWindow.length;
  String get _storageKey => 'quiz_draft_$quizToken';

  /// 1. Restore locally cached answers (and optional server-restored drafts)
  Future<void> initialize({Map<String, dynamic>? serverSavedAnswers}) async {
    final prefs = await SharedPreferences.getInstance();
    final rawLocal = prefs.getString(_storageKey);

    final Map<String, String> merged = {};

    if (serverSavedAnswers != null) {
      serverSavedAnswers.forEach((key, value) {
        if (value != null) {
          merged[key.toString()] = value.toString();
        }
      });
    }

    if (rawLocal != null && rawLocal.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLocal) as Map<String, dynamic>;
        decoded.forEach((key, value) {
          if (value != null) {
            merged[key.toString()] = value.toString();
          }
        });
      } catch (_) {}
    }

    _answers = merged;
    await _persistLocal();
    notifyListeners();
  }

  /// Start the 5-second background sync loop once the exam begins
  void startBackgroundSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(_syncInterval, (_) {
      flushWindow();
    });
  }

  /// 2. Optimistic UI Selection (0ms UI Update + Add to Sliding Window)
  void selectAnswer(String questionId, String optionId) {
    _answers[questionId] = optionId;
    _pendingWindow[questionId] = optionId;
    notifyListeners();

    _persistLocal();

    if (_pendingWindow.length >= _windowBatchThreshold) {
      flushWindow();
    }
  }

  /// 3. Background Flush (Transaction Later + ACK Slide)
  Future<void> flushWindow() async {
    if (_isFlushing || _pendingWindow.isEmpty) return;

    final snapshot = Map<String, String>.from(_pendingWindow);
    final batch = snapshot.entries
        .map((e) => {
              'question_id': int.tryParse(e.key) ?? e.key,
              'selected_option_id': int.tryParse(e.value) ?? e.value,
            })
        .toList();

    _isFlushing = true;
    _syncStatus = 'syncing';
    notifyListeners();

    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (cookieHeader != null && cookieHeader!.isNotEmpty)
          'Cookie': cookieHeader!,
        if (authToken != null && authToken!.isNotEmpty)
          'Authorization': 'Bearer $authToken',
      };

      final response = await http
          .post(
            Uri.parse(ApiConfig.syncAnswersUrl),
            headers: headers,
            body: jsonEncode({
              'token': quizToken,
              'answers': batch,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final ackedIds = (data['synced_question_ids'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toSet();

        // Slide the window: remove only ACKed items unchanged while in-flight
        snapshot.forEach((qId, optId) {
          if (ackedIds.contains(qId) && _pendingWindow[qId] == optId) {
            _pendingWindow.remove(qId);
          }
        });

        _syncStatus = _pendingWindow.isEmpty ? 'saved' : 'syncing';
      } else {
        _syncStatus = 'offline';
      }
    } catch (_) {
      // Offline or timeout: keep items in window to retry next cycle
      _syncStatus = 'offline';
    } finally {
      _isFlushing = false;
      notifyListeners();
    }
  }

  /// 4. Clear local cache after final submit succeeds
  Future<void> clearLocalDraft() async {
    _syncTimer?.cancel();
    _pendingWindow.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    notifyListeners();
  }

  Future<void> _persistLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_answers));
    } catch (_) {}
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }
}