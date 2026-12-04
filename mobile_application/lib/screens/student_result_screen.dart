import 'package:flutter/material.dart';
import '../services/student_service.dart';

class StudentResultScreen extends StatefulWidget {
  final int attemptId;
  final String quizTitle;

  const StudentResultScreen({
    super.key,
    required this.attemptId,
    required this.quizTitle,
  });

  @override
  State<StudentResultScreen> createState() => _StudentResultScreenState();
}

class _StudentResultScreenState extends State<StudentResultScreen> {
  final _studentService = StudentService();
  bool _isLoading = true;
  String? _error;
  AttemptResultDetail? _detail;

  @override
  void initState() {
    super.initState();
    _loadResult();
  }

  Future<void> _loadResult() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _studentService.fetchAttemptResult(widget.attemptId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _detail = res.detail;
      _error = res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.quizTitle),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_clock, size: 54, color: Colors.orange),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadResult,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _buildBody(_detail!),
    );
  }

  Widget _buildBody(AttemptResultDetail detail) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Score Summary Banner
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Colors.indigo, Colors.blueAccent],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              const Text(
                'Total Score',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Text(
                '${detail.totalScore}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (detail.totalQuestions > 0)
                Text(
                  'Questions: ${detail.totalQuestions}',
                  style: const TextStyle(color: Colors.white70),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Weak-Area Insights Card
        if (detail.weakAreas.isNotEmpty) ...[
          Card(
            color: Colors.amber.shade50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.amber.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.lightbulb_outline, color: Colors.orange),
                      SizedBox(width: 8),
                      Text(
                        'Weak-Area Insights',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...detail.weakAreas.map(
                    (w) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '• Unit ${w.unit} (${w.unitTitle}) — ${w.accuracy}% accuracy'
                        '${w.topics != null && w.topics!.isNotEmpty ? "\n  Focus on: ${w.topics}" : ""}',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        const Text(
          'Question-by-Question Review',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        ...List.generate(detail.questions.length, (index) {
          final q = detail.questions[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Question ${index + 1}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.indigo,
                        ),
                      ),
                      Chip(
                        label: Text('${q.marksAwarded} / ${q.marks} Marks'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    q.questionTxt,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...q.options.map((opt) => _buildOptionTile(opt)),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildOptionTile(OptionReviewItem opt) {
    Color bgColor = Colors.grey.shade100;
    Color borderColor = Colors.grey.shade300;
    IconData icon = Icons.circle_outlined;
    Color iconColor = Colors.grey;
    String tag = '';

    if (opt.status == 'correct') {
      bgColor = Colors.green.shade50;
      borderColor = Colors.green;
      icon = Icons.check_circle;
      iconColor = Colors.green;
      tag = ' (Your Answer)';
    } else if (opt.status == 'wrong') {
      bgColor = Colors.red.shade50;
      borderColor = Colors.red;
      icon = Icons.cancel;
      iconColor = Colors.red;
      tag = ' (Your Answer)';
    } else if (opt.status == 'missed') {
      bgColor = Colors.teal.shade50;
      borderColor = Colors.teal;
      icon = Icons.check_circle_outline;
      iconColor = Colors.teal;
      tag = ' (Correct Answer)';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${opt.text}$tag', style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}