import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/api_config.dart';
import '../../services/professor_service.dart';
import 'prof_shared_widgets.dart';

class ProfGenerateExamPaperPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;

  const ProfGenerateExamPaperPage({super.key, required this.mappings});

  @override
  State<ProfGenerateExamPaperPage> createState() =>
      _ProfGenerateExamPaperPageState();
}

class _ProfGenerateExamPaperPageState extends State<ProfGenerateExamPaperPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  String _examType = 'mid_sem';
  String _academicYear = '2025-2026';
  bool _isGenerating = false;
  bool _isImportingCsv = false;
  bool _loadingPastPapers = false;
  List<ProfPastPaperItem> _pastPapers = [];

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
    _loadPastPapers();
  }

  Future<void> _loadPastPapers() async {
    setState(() => _loadingPastPapers = true);
    final list =
        await _profService.fetchPastPapers(courseId: _selectedCourseId);
    if (!mounted) return;
    setState(() {
      _loadingPastPapers = false;
      _pastPapers = list;
    });
  }

  String get _selectedCourseName {
    if (_selectedCourseId == null) return 'Subject';
    for (final m in widget.mappings) {
      if (m.courseId == _selectedCourseId) return m.courseName;
    }
    return 'Subject';
  }

  List _buildDefaultBlueprintSections() {
    if (_examType == 'mid_sem') {
      return [
        {
          'question_number': 'Q.1',
          'instructions': 'Answer all multiple-choice questions.',
          'total_section_marks': 5,
          'sub_parts': List.generate(
            5,
            (i) => {
              'sub_label': '${String.fromCharCode(97 + i)}.',
              'marks': 1,
              'type': 'MCQ',
              'units': ['1', '2'],
              'mode': 'auto',
            },
          ),
          'or_sub_parts': [],
        },
        {
          'question_number': 'Q.2',
          'instructions': 'Attempt any one set (Q.2 OR Q.2).',
          'total_section_marks': 5,
          'sub_parts': [
            {
              'sub_label': 'a.',
              'marks': 3,
              'type': 'Descriptive',
              'units': ['1'],
              'mode': 'auto',
            },
            {
              'sub_label': 'b.',
              'marks': 2,
              'type': 'Descriptive',
              'units': ['2'],
              'mode': 'auto',
            },
          ],
          'or_sub_parts': [
            {
              'sub_label': 'a.',
              'marks': 3,
              'type': 'Descriptive',
              'units': ['1'],
              'mode': 'auto',
            },
            {
              'sub_label': 'b.',
              'marks': 2,
              'type': 'Descriptive',
              'units': ['2'],
              'mode': 'auto',
            },
          ],
        },
        {
          'question_number': 'Q.3',
          'instructions': 'Answer the following in detail.',
          'total_section_marks': 5,
          'sub_parts': [
            {
              'sub_label': 'a.',
              'marks': 5,
              'type': 'Descriptive',
              'units': ['1', '2'],
              'mode': 'auto',
            },
          ],
          'or_sub_parts': [],
        },
        {
          'question_number': 'Q.4',
          'instructions': 'Answer the following in detail.',
          'total_section_marks': 5,
          'sub_parts': [
            {
              'sub_label': 'a.',
              'marks': 5,
              'type': 'Descriptive',
              'units': ['1', '2'],
              'mode': 'auto',
            },
          ],
          'or_sub_parts': [],
        },
      ];
    }

    return List.generate(5, (idx) {
      final unitStr = '${idx + 1}';
      return {
        'question_number': 'Q.${idx + 1}',
        'instructions': 'Attempt either main or OR choice.',
        'total_section_marks': 8,
        'sub_parts': [
          {
            'sub_label': 'a.',
            'marks': 4,
            'type': 'Descriptive',
            'units': [unitStr],
            'mode': 'auto',
          },
          {
            'sub_label': 'b.',
            'marks': 4,
            'type': 'Descriptive',
            'units': [unitStr],
            'mode': 'auto',
          },
        ],
        'or_sub_parts': [
          {
            'sub_label': 'a.',
            'marks': 4,
            'type': 'Descriptive',
            'units': [unitStr],
            'mode': 'auto',
          },
          {
            'sub_label': 'b.',
            'marks': 4,
            'type': 'Descriptive',
            'units': [unitStr],
            'mode': 'auto',
          },
        ],
      };
    });
  }

  Future<void> _handleImportPaperCsv() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a Semester and Course first.'),
        ),
      );
      return;
    }

    const sampleCsv =
        'Question_Text,Marks,Question_Type,Unit,Bloom_Level,Course_Outcome,Option_A,Option_B,Option_C,Option_D,Correct_Option\n'
        '"Define Normalization and explain 1NF, 2NF, and 3NF.",5,Descriptive,1,Understand,CO1,,,,,\n'
        '"Explain ACID properties in database transactions.",3,Descriptive,2,Analyze,CO2,,,,,';

    String csvInput = sampleCsv;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Exam Questions (CSV)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste Descriptive or MCQ question rows in CSV format to import into this course bank:',
                style: TextStyle(fontSize: 12.5, color: Colors.black54),
              ),
              const SizedBox(height: 10),
              TextFormField(
                initialValue: sampleCsv,
                maxLines: 7,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                decoration: const InputDecoration(border: OutlineInputBorder()),
                onChanged: (v) => csvInput = v,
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
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF635BFF),
              foregroundColor: Colors.white,
            ),
            child: const Text('Import & Sync'),
          ),
        ],
      ),
    );

    if (confirmed != true || csvInput.trim().isEmpty) return;

    setState(() => _isImportingCsv = true);
    final bytes = Uint8List.fromList(utf8.encode(csvInput.trim()));
    final res = await _profService.uploadPaperDocument(
      courseId: _selectedCourseId!,
      fileBytes: bytes,
      fileName: 'exam_questions_import.csv',
    );
    if (!mounted) return;
    setState(() => _isImportingCsv = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _generateBlueprintPaper() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a Semester and Course first.'),
        ),
      );
      return;
    }

    final isMid = _examType == 'mid_sem';
    final label =
        isMid ? 'Mid-Semester Examination' : 'End-Semester Examination';
    final totalMarks = isMid ? 20 : 40;

    final blueprint = <String, dynamic>{
      'course_id': _selectedCourseId,
      'paper_title': '$_selectedCourseName - $label',
      'exam_type': _examType,
      'total_marks': totalMarks,
      'academic_year': _academicYear,
      'questions': _buildDefaultBlueprintSections(),
    };

    setState(() => _isGenerating = true);
    final res = await _profService.generateCustomExamPaper(blueprint);
    if (!mounted) return;
    setState(() => _isGenerating = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );

    if (res.success) {
      await _loadPastPapers();
      if (res.createdId != null && res.createdId! > 0 && mounted) {
        _openPaperPreviewSheet(
            res.createdId!, '$_selectedCourseName - $label');
      }
    }
  }

  Future<void> _openPaperPreviewSheet(int paperId, String title) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final paper = await _profService.fetchPaperDetails(paperId);
    if (!mounted) return;
    Navigator.pop(context);

    final sections = paper?.sections ?? [];
    final docxUrl = '${ApiConfig.profExportPaperDocxUrl}/$paperId';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (_, scrollController) => Column(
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
                          paper?.paperTitle ?? title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Total Marks: ${paper?.totalMarks ?? '-'} • Year: ${paper?.academicYear ?? _academicYear}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: docxUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'DOCX export link copied! Open in browser to download .docx.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.download, size: 17),
                    label: const Text('DOCX Link'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: sections.isEmpty
                  ? const Center(
                      child: Text('No sections found in this paper.'))
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: sections.length,
                      itemBuilder: (_, idx) {
                        final sec = sections[idx];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${sec.questionNumber} — ${sec.instructions}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Chip(
                                      label:
                                          Text('${sec.totalSectionMarks}M'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ...sec.mainQuestions.map((q) => Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        '${q.subLabel} ${q.questionText} (${q.marks}M)',
                                        style:
                                            const TextStyle(fontSize: 13),
                                      ),
                                    )),
                                if (sec.orQuestions.isNotEmpty) ...[
                                  const Padding(
                                    padding:
                                        EdgeInsets.symmetric(vertical: 4),
                                    child: Center(
                                      child: Text(
                                        '— OR —',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.indigo,
                                        ),
                                      ),
                                    ),
                                  ),
                                  ...sec.orQuestions.map((q) => Padding(
                                        padding: const EdgeInsets.only(
                                            bottom: 4),
                                        child: Text(
                                          '${q.subLabel} ${q.questionText} (${q.marks}M)',
                                          style:
                                              const TextStyle(fontSize: 13),
                                        ),
                                      )),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Exam Paper Generator'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Past Papers',
            onPressed: _loadPastPapers,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadPastPapers,
        child: ListView(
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
              onCourseChanged: (v) {
                setState(() => _selectedCourseId = v);
                _loadPastPapers();
              },
              footerWidget: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Blueprint Schema:',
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
                      child: DropdownButton<String>(
                        value: _examType,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        items: const [
                          DropdownMenuItem(
                            value: 'mid_sem',
                            child:
                                Text('Mid-Sem Exam (20 Marks • Units 1–2)'),
                          ),
                          DropdownMenuItem(
                            value: 'end_sem',
                            child:
                                Text('End-Sem Exam (40 Marks • Units 1–5)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _examType = v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Academic Session:',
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
                      child: DropdownButton<String>(
                        value: _academicYear,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        items: const [
                          DropdownMenuItem(
                              value: '2025-2026', child: Text('2025-2026')),
                          DropdownMenuItem(
                              value: '2026-2027', child: Text('2026-2027')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _academicYear = v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed:
                        (_isImportingCsv || _selectedCourseId == null)
                            ? null
                            : _handleImportPaperCsv,
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: Text(
                      _isImportingCsv
                          ? 'Importing Questions...'
                          : 'Import Questions (CSV)',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF635BFF),
                      side: const BorderSide(color: Color(0xFF635BFF)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: (_isGenerating || _selectedCourseId == null)
                          ? null
                          : _generateBlueprintPaper,
                      icon: const Icon(Icons.description),
                      label: Text(
                        _isGenerating
                            ? 'Generating Paper...'
                            : 'Generate Final Question Paper',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF635BFF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Past Generated Question Papers',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingPastPapers)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_pastPapers.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'No question papers generated yet. Select a course above and tap "Generate Final Question Paper".',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              )
            else
              ..._pastPapers.map((paper) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      title: Text(
                        paper.paperTitle,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${paper.courseName} • ${paper.totalMarks} Marks • ${paper.academicYear}',
                      ),
                      trailing: ElevatedButton(
                        onPressed: () => _openPaperPreviewSheet(
                            paper.id, paper.paperTitle),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF635BFF),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Preview'),
                      ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}