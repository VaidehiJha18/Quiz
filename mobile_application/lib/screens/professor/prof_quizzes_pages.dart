import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/professor_service.dart';
import 'prof_shared_widgets.dart';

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

    String editedTitle = quiz.quizTitle;
    final selectedDivs = <ProfDivisionItem>[];
    if (divisions.isNotEmpty) selectedDivs.add(divisions.first);
    int timeLimit = quiz.timeLimit > 0 ? quiz.timeLimit : 15;
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(hours: 2));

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
          title: const Text('Schedule & Publish Quiz'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  initialValue: quiz.quizTitle,
                  decoration: const InputDecoration(
                    labelText: 'Quiz Title',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onChanged: (v) => editedTitle = v,
                ),
                const SizedBox(height: 12),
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
              onPressed:
                  selectedDivs.isEmpty ? null : () => Navigator.pop(ctx, true),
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
      final finalTitle =
          editedTitle.trim().isEmpty ? quiz.quizTitle : editedTitle.trim();
      final res = await _profService.publishQuiz(
        quizId: quiz.id,
        quizTitle: finalTitle,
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
                                      child: Text(q.isPublished
                                          ? 'Published'
                                          : 'Publish'),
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
                                    if (q.quizToken.isNotEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () {
                                          final invite =
                                              'Quiz: ${q.quizTitle}\nCourse: ${q.courseName}\nToken: ${q.quizToken}';
                                          Clipboard.setData(
                                              ClipboardData(text: invite));
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                                content: Text(
                                                    'Quiz invite copied to clipboard!')),
                                          );
                                        },
                                        icon:
                                            const Icon(Icons.share, size: 15),
                                        label: const Text('Share'),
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