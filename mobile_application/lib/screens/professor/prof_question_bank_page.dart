import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/professor_service.dart';
import 'prof_shared_widgets.dart';

class ProfQuestionBankPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuestionItem> initialQuestions;

  const ProfQuestionBankPage({
    super.key,
    required this.mappings,
    required this.initialQuestions,
  });

  @override
  State<ProfQuestionBankPage> createState() => _ProfQuestionBankPageState();
}

class _ProfQuestionBankPageState extends State<ProfQuestionBankPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  String _activeTab = 'mine';
  int? _selectedUnitFilter;
  String _searchQuery = '';
  bool _isLoading = false;
  bool _isUploadingCsv = false;
  List<ProfQuestionItem> _myQuestions = [];
  List<ProfQuestionItem> _allCourseQuestions = [];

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

  Future<void> _fetchQuestionsForSelectedCourse() async {
    if (_selectedCourseId == null) {
      setState(() {
        _myQuestions = [];
        _allCourseQuestions = [];
      });
      return;
    }

    setState(() => _isLoading = true);
    final results = await Future.wait([
      _profService.fetchMyQuestions(courseId: _selectedCourseId),
      _profService.fetchCourseQuestions(_selectedCourseId!),
    ]);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      final mine = results[0];
      final all = results[1];
      _allCourseQuestions = all;
      _myQuestions = mine.isNotEmpty ? mine : all;
    });
  }

  Future<void> _handleGetCsvTemplate() async {
    final csvText = await _profService.fetchCsvTemplate();
    await Clipboard.setData(ClipboardData(text: csvText));
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('CSV Template Copied'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The 11-column Question Bank CSV template has been copied to your clipboard. Edit your rows in Excel/Sheets, copy the CSV text, and tap Bulk Upload.',
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  csvText,
                  style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF635BFF),
              foregroundColor: Colors.white,
            ),
            child: const Text('Got It'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBulkCsvUpload() async {
    if (_selectedCourseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Please select a Semester and Course first before bulk uploading.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final template = await _profService.fetchCsvTemplate();
    if (!mounted) return;

    String csvInput = template;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bulk Upload Questions (CSV)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste your CSV rows below (keeping the header row) and tap Upload to Bank:',
                style: TextStyle(fontSize: 12.5, color: Colors.black54),
              ),
              const SizedBox(height: 10),
              TextFormField(
                initialValue: template,
                maxLines: 8,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Question_Text,Question_Type,Unit,...',
                ),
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
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
            ),
            child: const Text('Upload to Bank'),
          ),
        ],
      ),
    );

    if (confirmed != true || csvInput.trim().isEmpty) return;

    setState(() => _isUploadingCsv = true);
    final bytes = Uint8List.fromList(utf8.encode(csvInput.trim()));
    final res = await _profService.bulkUploadQuestionsCsv(
      courseId: _selectedCourseId!,
      fileBytes: bytes,
      fileName: 'bulk_questions_upload.csv',
    );
    if (!mounted) return;
    setState(() => _isUploadingCsv = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );

    if (res.success) {
      _fetchQuestionsForSelectedCourse();
    }
  }

  Future<void> _openQuestionEditorModal({ProfQuestionItem? existing}) async {
    final isEditing = existing != null;
    int courseId = existing?.courseId ??
        _selectedCourseId ??
        (widget.mappings.isNotEmpty ? widget.mappings.first.courseId : 0);
    int unit = existing?.unit ?? 1;
    String correct = ['A', 'B', 'C', 'D'].contains(existing?.correctOption)
        ? existing!.correctOption
        : 'A';

    String qText = existing?.questionText ?? '';
    String optA = existing?.optionA ?? '';
    String optB = existing?.optionB ?? '';
    String optC = existing?.optionC ?? '';
    String optD = existing?.optionD ?? '';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isEditing
              ? 'Edit Question #${existing.id}'
              : 'Add Question Manually'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.mappings.isNotEmpty)
                  DropdownButtonFormField<int>(
                    initialValue:
                        widget.mappings.any((m) => m.courseId == courseId)
                            ? courseId
                            : widget.mappings.first.courseId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Course',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.mappings
                        .map((m) => DropdownMenuItem<int>(
                              value: m.courseId,
                              child: Text(m.courseName),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => courseId = v);
                    },
                  ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: qText,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Question Text',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => qText = v,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: optA,
                  decoration: const InputDecoration(
                    labelText: 'Option A',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => optA = v,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: optB,
                  decoration: const InputDecoration(
                    labelText: 'Option B',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => optB = v,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: optC,
                  decoration: const InputDecoration(
                    labelText: 'Option C',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => optC = v,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: optD,
                  decoration: const InputDecoration(
                    labelText: 'Option D',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => optD = v,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: correct,
                        decoration: const InputDecoration(
                          labelText: 'Correct Option',
                          border: OutlineInputBorder(),
                        ),
                        items: ['A', 'B', 'C', 'D']
                            .map((o) => DropdownMenuItem(
                                value: o, child: Text('Option $o')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => correct = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: [1, 2, 3, 4, 5].contains(unit) ? unit : 1,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          border: OutlineInputBorder(),
                        ),
                        items: [1, 2, 3, 4, 5]
                            .map((u) => DropdownMenuItem<int>(
                                  value: u,
                                  child: Text('Unit $u'),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModalState(() => unit = v);
                        },
                      ),
                    ),
                  ],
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
              child: Text(isEditing ? 'Update' : 'Save Question'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && qText.trim().isNotEmpty) {
      final res = isEditing
          ? await _profService.updateQuestionInBank(
              questionId: existing.id,
              courseId: courseId,
              unit: unit,
              questionText: qText,
              optionA: optA,
              optionB: optB,
              optionC: optC,
              optionD: optD,
              correctOption: correct,
            )
          : await _profService.addQuestionToBank(
              courseId: courseId,
              unit: unit,
              questionText: qText,
              optionA: optA,
              optionB: optB,
              optionC: optC,
              optionD: optD,
              correctOption: correct,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? Colors.green : Colors.red,
        ),
      );
      if (res.success && _selectedCourseId != null) {
        _fetchQuestionsForSelectedCourse();
      }
    }
  }

  Future<void> _confirmDeleteQuestion(ProfQuestionItem q) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Question?'),
        content: Text('Delete Question #${q.id} from the question bank?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final res = await _profService.deleteQuestionFromBank(q.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      if (res.success) _fetchQuestionsForSelectedCourse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseList =
        _activeTab == 'mine' ? _myQuestions : _allCourseQuestions;
    final displayedQuestions = baseList.where((q) {
      final matchesUnit =
          _selectedUnitFilter == null || q.unit == _selectedUnitFilter;
      final query = _searchQuery.trim().toLowerCase();
      final matchesText = query.isEmpty ||
          q.questionText.toLowerCase().contains(query) ||
          q.optionA.toLowerCase().contains(query) ||
          q.optionB.toLowerCase().contains(query) ||
          q.optionC.toLowerCase().contains(query) ||
          q.optionD.toLowerCase().contains(query);
      return matchesUnit && matchesText;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Question Bank'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (_selectedCourseId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _fetchQuestionsForSelectedCourse,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchQuestionsForSelectedCourse,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _handleGetCsvTemplate,
                  icon: const Icon(Icons.description_outlined, size: 17),
                  label: const Text(
                    'CSV Template',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF635BFF),
                    side: const BorderSide(color: Color(0xFF635BFF)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _isUploadingCsv ? null : _handleBulkCsvUpload,
                  icon: const Icon(Icons.upload_file, size: 17),
                  label: Text(
                    _isUploadingCsv ? 'Uploading...' : 'Bulk Upload',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openQuestionEditorModal(),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text(
                    'Add Manually',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF635BFF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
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
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onProgramChanged: (v) => setState(() {
                _selectedProgram = v;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onDepartmentChanged: (v) => setState(() {
                _selectedDepartment = v;
                _selectedSemester = null;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onSemesterChanged: (v) => setState(() {
                _selectedSemester = v;
                _selectedCourseId = null;
                _myQuestions = [];
                _allCourseQuestions = [];
              }),
              onCourseChanged: (v) {
                setState(() {
                  _selectedCourseId = v;
                  _selectedUnitFilter = null;
                  _searchQuery = '';
                });
                _fetchQuestionsForSelectedCourse();
              },
            ),
            const SizedBox(height: 16),
            if (_selectedCourseId != null) ...[
              Row(
                children: [
                  _pillTab(
                    label: 'My Questions (${_myQuestions.length})',
                    isSelected: _activeTab == 'mine',
                    onTap: () => setState(() => _activeTab = 'mine'),
                  ),
                  const SizedBox(width: 8),
                  _pillTab(
                    label:
                        'All Course Questions (${_allCourseQuestions.length})',
                    isSelected: _activeTab == 'all',
                    onTap: () => setState(() => _activeTab = 'all'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: InputDecoration(
                  hintText: 'Search questions or options...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [null, 1, 2, 3, 4, 5].map((unitVal) {
                    final isSelected = _selectedUnitFilter == unitVal;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                            unitVal == null ? 'All Units' : 'Unit $unitVal'),
                        selected: isSelected,
                        selectedColor: const Color(0xFF635BFF),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF334155),
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedUnitFilter = unitVal),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_selectedCourseId == null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.filter_list_rounded,
                        size: 36, color: Color(0xFF635BFF)),
                    SizedBox(height: 8),
                    Text(
                      'Select a Semester and Course above',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Pick your Semester and Course to load questions, filter by unit, or bulk upload CSV rows.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                  ],
                ),
              )
            else if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (displayedQuestions.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No questions match this filter.\nUse "Bulk Upload" or "+ Add Manually" at the top to add questions.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              )
            else
              ...displayedQuestions.asMap().entries.map((entry) {
                return _buildStructuredQuestionCard(entry.key + 1, entry.value);
              }),
          ],
        ),
      ),
    );
  }

  Widget _pillTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF635BFF) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color:
                  isSelected ? const Color(0xFF635BFF) : Colors.grey.shade300,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStructuredQuestionCard(int displayNumber, ProfQuestionItem q) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '#$displayNumber',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Unit ${q.unit}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4F46E5),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    q.questionType,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4338CA),
                    ),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 30,
                  child: ElevatedButton(
                    onPressed: () => _openQuestionEditorModal(existing: q),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Edit',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 30,
                  child: ElevatedButton(
                    onPressed: () => _confirmDeleteQuestion(q),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Del',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              q.questionText,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _optionTile(
                    letter: 'A',
                    text: q.optionA,
                    isCorrect: q.correctOption == 'A',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _optionTile(
                    letter: 'B',
                    text: q.optionB,
                    isCorrect: q.correctOption == 'B',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _optionTile(
                    letter: 'C',
                    text: q.optionC,
                    isCorrect: q.correctOption == 'C',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _optionTile(
                    letter: 'D',
                    text: q.optionD,
                    isCorrect: q.correctOption == 'D',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionTile({
    required String letter,
    required String text,
    required bool isCorrect,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isCorrect ? const Color(0xFFDCFCE7) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCorrect ? const Color(0xFF22C55E) : const Color(0xFFE2E8F0),
          width: isCorrect ? 1.4 : 1,
        ),
      ),
      child: Text(
        isCorrect ? '$letter. $text ✓' : '$letter. $text',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: isCorrect ? FontWeight.bold : FontWeight.normal,
          color: isCorrect ? const Color(0xFF15803D) : const Color(0xFF334155),
          height: 1.25,
        ),
      ),
    );
  }
}