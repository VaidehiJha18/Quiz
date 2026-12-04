
// vaidehi
import 'package:flutter/material.dart';
import '../services/student_service.dart';

class StudentResultScreen extends StatefulWidget {
  final String attemptId;
  final String? authToken;
  final String? cookieHeader;
  final String? justSubmittedMessage;

  const StudentResultScreen({
    super.key,
    required this.attemptId,
    this.authToken,
    this.cookieHeader,
    this.justSubmittedMessage,
  });

  @override
  State<StudentResultScreen> createState() => _StudentResultScreenState();
}

class _StudentResultScreenState extends State<StudentResultScreen> {
  late final StudentService _studentService;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _studentService = StudentService(
      authToken: widget.authToken,
      cookieHeader: widget.cookieHeader,
    );
    _loadReview();
  }

  Future<void> _loadReview() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final review = await _studentService.fetchAttemptReview(widget.attemptId);
      if (!mounted) return;
      setState(() {
        _data = review;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Color _optionColor(String status) {
    switch (status) {
      case 'correct':
        return Colors.green.shade100;
      case 'wrong':
        return Colors.red.shade100;
      case 'missed':
        return Colors.teal.shade50;
      default:
        return Colors.grey.shade100;
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = Map<String, dynamic>.from(_data?['meta'] ?? {});
    final questions = (_data?['questions'] as List? ?? []);

    final title = (meta['quiz_title'] ?? 'Quiz Result').toString();
    final score = meta['total_score']?.toString() ?? '0';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (widget.justSubmittedMessage != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(widget.justSubmittedMessage!),
                      ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Text('Your Score', style: TextStyle(color: Colors.black54)),
                            const SizedBox(height: 4),
                            Text(
                              score,
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF3F51B5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...questions.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final q = Map<String, dynamic>.from(entry.value);
                      final opts = (q['options'] as List? ?? []);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Q${idx + 1}. ${q['question_txt'] ?? q['text'] ?? ''}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Marks Awarded: ${q['marks_awarded'] ?? 0} / ${q['marks'] ?? 1}',
                                style: const TextStyle(fontSize: 12, color: Colors.black54),
                              ),
                              const SizedBox(height: 10),
                              ...opts.map((o) {
                                final opt = Map<String, dynamic>.from(o);
                                final status = (opt['status'] ?? 'neutral').toString();
                                return Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _optionColor(status),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(child: Text((opt['text'] ?? '').toString())),
                                      if (status != 'neutral')
                                        Text(
                                          status.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}