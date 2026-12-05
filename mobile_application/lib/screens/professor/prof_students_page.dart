import 'package:flutter/material.dart';
import '../../services/professor_service.dart';

class ProfManageStudentsPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;

  const ProfManageStudentsPage({super.key, required this.mappings});

  @override
  State<ProfManageStudentsPage> createState() => _ProfManageStudentsPageState();
}

class _ProfManageStudentsPageState extends State<ProfManageStudentsPage> {
  final _profService = ProfessorService();

  int? _selectedCourseId;
  int? _selectedDivisionId;
  List<ProfDivisionItem> _divisions = [];
  List<ProfStudentRosterItem> _roster = [];
  bool _loadingDivisions = false;
  bool _loadingRoster = false;

  String _searchQuery = '';
  String _statusFilter = 'All';

  List<ProfCourseMapping> get _uniqueCourses {
    final seen = <int>{};
    return widget.mappings.where((m) {
      if (seen.contains(m.courseId)) return false;
      seen.add(m.courseId);
      return true;
    }).toList();
  }

  Future<void> _onSubjectChanged(int? courseId) async {
    setState(() {
      _selectedCourseId = courseId;
      _selectedDivisionId = null;
      _divisions = [];
      _roster = [];
      _loadingDivisions = courseId != null;
    });

    if (courseId != null) {
      final divs = await _profService.fetchDivisions(courseId);
      if (!mounted) return;
      setState(() {
        _divisions = divs;
        _loadingDivisions = false;
      });
    }
  }

  Future<void> _onDivisionChanged(int? divisionId) async {
    setState(() {
      _selectedDivisionId = divisionId;
      _roster = [];
    });
    await _loadRoster();
  }

  Future<void> _loadRoster() async {
    if (_selectedCourseId == null || _selectedDivisionId == null) return;
    setState(() => _loadingRoster = true);
    final items = await _profService.fetchCourseRoster(
      courseId: _selectedCourseId!,
      divisionId: _selectedDivisionId!,
    );
    if (!mounted) return;
    setState(() {
      _loadingRoster = false;
      _roster = items;
    });
  }

  Widget _statusBadge(String status) {
    Color bg;
    Color fg;
    switch (status) {
      case 'Good':
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
        break;
      case 'Average':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        break;
      case 'Needs Support':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFB91C1C);
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  Future<void> _openStudentHistoryModal(ProfStudentRosterItem student) async {
    if (_selectedCourseId == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (ctx, scrollController) =>
            FutureBuilder<List<ProfStudentHistoryEntry>>(
          future: _profService.fetchStudentCourseHistory(
            studentId: student.studentId,
            courseId: _selectedCourseId!,
          ),
          builder: (context, snapshot) {
            final entries = snapshot.data ?? [];
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              student.studentName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Enrollment: ${student.enrollmentNo} • Avg: ${student.avgScore != null ? student.avgScore!.toStringAsFixed(1) : "N/A"}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _statusBadge(student.status),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : entries.isEmpty
                          ? const Center(
                              child: Text(
                                'No quiz attempts recorded for this student yet.',
                                style: TextStyle(color: Colors.black54),
                              ),
                            )
                          : ListView.builder(
                              controller: scrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: entries.length,
                              itemBuilder: (_, idx) {
                                final item = entries[idx];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ListTile(
                                    title: Text(
                                      item.quizTitle,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      'Score: ${item.score} / ${item.totalMarks} • ${item.submitTime}',
                                    ),
                                    trailing: item.attemptId > 0
                                        ? TextButton.icon(
                                            onPressed: () =>
                                                _promptGradeOverride(item),
                                            icon: const Icon(Icons.edit,
                                                size: 16),
                                            label: const Text('Edit Score'),
                                          )
                                        : null,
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

  Future<void> _promptGradeOverride(ProfStudentHistoryEntry entry) async {
    String updatedScoreText = entry.score.toString();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Override Score: ${entry.quizTitle}'),
        content: TextFormField(
          initialValue: entry.score.toString(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'New Score',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => updatedScoreText = v,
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
            child: const Text('Save Grade'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final parsed = double.tryParse(updatedScoreText.trim());
      if (parsed == null) return;
      final res = await _profService.overrideStudentGrade(
        attemptId: entry.attemptId,
        newScore: parsed,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? Colors.green : Colors.red,
        ),
      );
      if (res.success) _loadRoster();
    }
  }

  @override
  Widget build(BuildContext context) {
    final courses = _uniqueCourses;
    final filteredRoster = _roster.where((s) {
      final matchesStatus =
          _statusFilter == 'All' || s.status == _statusFilter;
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          s.studentName.toLowerCase().contains(q) ||
          s.enrollmentNo.toLowerCase().contains(q);
      return matchesStatus && matchesSearch;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Manage Students'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (_selectedCourseId != null && _selectedDivisionId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Roster',
              onPressed: _loadRoster,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadRoster,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Manage Students',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'View division rosters, track quiz attempts, and monitor student performance.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const Divider(height: 24),
                  const Text(
                    '1. SELECT SUBJECT',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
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
                        value:
                            courses.any((c) => c.courseId == _selectedCourseId)
                                ? _selectedCourseId
                                : null,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        hint: const Text('-- Select Subject --'),
                        items: courses
                            .map((c) => DropdownMenuItem<int>(
                                  value: c.courseId,
                                  child: Text(
                                    c.courseName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: _onSubjectChanged,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '2. SELECT DIVISION',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _selectedCourseId == null
                          ? const Color(0xFFF1F5F9)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value:
                            _divisions.any((d) => d.id == _selectedDivisionId)
                                ? _selectedDivisionId
                                : null,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        hint: Text(
                          _loadingDivisions
                              ? 'Loading divisions...'
                              : '-- Select Division --',
                        ),
                        items: _divisions
                            .map((d) => DropdownMenuItem<int>(
                                  value: d.id,
                                  child: Text('Division ${d.divisionName}'),
                                ))
                            .toList(),
                        onChanged: _selectedCourseId == null
                            ? null
                            : _onDivisionChanged,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_selectedCourseId == null || _selectedDivisionId == null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Text(
                  'Please select a subject and division to view the student roster.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF64748B),
                  ),
                ),
              )
            else if (_loadingRoster)
              const Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              TextField(
                decoration: InputDecoration(
                  hintText: 'Search by student name or enrollment no...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    'All',
                    'Good',
                    'Average',
                    'Needs Support',
                    'Not Attempted'
                  ].map((st) {
                    final selected = _statusFilter == st;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(st),
                        selected: selected,
                        selectedColor: const Color(0xFF635BFF),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? Colors.white
                              : const Color(0xFF334155),
                        ),
                        onSelected: (_) => setState(() => _statusFilter = st),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              if (filteredRoster.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    _roster.isEmpty
                        ? 'No students enrolled in this subject & division yet.'
                        : 'No students match your search/status filter.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF64748B)),
                  ),
                )
              else
                ...filteredRoster.map((student) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: InkWell(
                        onTap: () => _openStudentHistoryModal(student),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      student.studentName,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                  _statusBadge(student.status),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Enrollment: ${student.enrollmentNo}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  _miniStatChip(
                                    label:
                                        'Attempted: ${student.quizzesAttemptedDisplay}',
                                    bg: const Color(0xFFEEF2FF),
                                    fg: const Color(0xFF4338CA),
                                  ),
                                  const SizedBox(width: 8),
                                  _miniStatChip(
                                    label:
                                        'Avg Score: ${student.avgScore != null ? student.avgScore!.toStringAsFixed(1) : "—"}',
                                    bg: const Color(0xFFF0FDF4),
                                    fg: const Color(0xFF15803D),
                                  ),
                                  const Spacer(),
                                  const Text(
                                    'History ›',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF635BFF),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniStatChip({
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}