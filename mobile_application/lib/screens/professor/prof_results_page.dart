import 'package:flutter/material.dart';
import '../../services/professor_service.dart';
import 'prof_shared_widgets.dart';

class ProfResultsTrackingPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> quizzes;

  const ProfResultsTrackingPage({
    super.key,
    required this.mappings,
    required this.quizzes,
  });

  @override
  State<ProfResultsTrackingPage> createState() =>
      _ProfResultsTrackingPageState();
}

class _ProfResultsTrackingPageState extends State<ProfResultsTrackingPage> {
  final _profService = ProfessorService();

  String? _selectedSchool;
  String? _selectedProgram;
  String? _selectedDepartment;
  String? _selectedSemester;
  int? _selectedCourseId;

  int? _selectedQuizId;
  String _activeTab = 'submitted';
  bool _loading = false;
  bool _isPublishing = false;

  List<ProfStudentSubmission> _submissions = [];
  List<ProfPendingStudent> _pendingStudents = [];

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

  List<ProfQuizItem> _quizzesForSelectedCourse() {
    if (_selectedCourseId == null) return [];
    return widget.quizzes
        .where((q) => q.courseId == _selectedCourseId)
        .toList();
  }

  Future<void> _loadTracking(int quizId) async {
    setState(() {
      _selectedQuizId = quizId;
      _loading = true;
    });
    final res = await Future.wait([
      _profService.fetchQuizSubmissions(quizId),
      _profService.fetchPendingStudents(quizId),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _submissions = res[0] as List<ProfStudentSubmission>;
      _pendingStudents = res[1] as List<ProfPendingStudent>;
    });
  }

  Future<void> _publishAllResults() async {
    final ids =
        _submissions.map((s) => s.attemptId).where((id) => id > 0).toList();
    if (ids.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No student submissions available to publish yet.'),
        ),
      );
      return;
    }

    setState(() => _isPublishing = true);
    final res = await _profService.publishQuizResults(ids);
    if (!mounted) return;
    setState(() => _isPublishing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? Colors.green : Colors.red,
      ),
    );
    if (res.success && _selectedQuizId != null) {
      _loadTracking(_selectedQuizId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courseQuizzes = _quizzesForSelectedCourse();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Quiz Responses & Tracking'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (_selectedQuizId != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Responses',
              onPressed: () => _loadTracking(_selectedQuizId!),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (_selectedQuizId != null) {
            await _loadTracking(_selectedQuizId!);
          }
        },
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
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onProgramChanged: (v) => setState(() {
                _selectedProgram = v;
                _selectedDepartment = null;
                _selectedSemester = null;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onDepartmentChanged: (v) => setState(() {
                _selectedDepartment = v;
                _selectedSemester = null;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onSemesterChanged: (v) => setState(() {
                _selectedSemester = v;
                _selectedCourseId = null;
                _selectedQuizId = null;
                _submissions = [];
                _pendingStudents = [];
              }),
              onCourseChanged: (v) {
                setState(() {
                  _selectedCourseId = v;
                  _selectedQuizId = null;
                  _submissions = [];
                  _pendingStudents = [];
                });
                final qList = _quizzesForSelectedCourse();
                if (qList.isNotEmpty) {
                  _loadTracking(qList.first.id);
                }
              },
            ),
            const SizedBox(height: 14),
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
                    Icon(Icons.fact_check_outlined,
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
                      'Choose your Semester and Course to inspect quiz responses and publish grades.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                  ],
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEDE9FE), Color(0xFFDBEAFE)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFC7D2FE)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select Quiz:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (courseQuizzes.isEmpty)
                      const Text(
                        'No quizzes generated for this course yet.',
                        style: TextStyle(color: Colors.black54, fontSize: 13.5),
                      )
                    else
                      Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF94A3B8)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: courseQuizzes
                                    .any((q) => q.id == _selectedQuizId)
                                ? _selectedQuizId
                                : courseQuizzes.first.id,
                            isExpanded: true,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            items: courseQuizzes
                                .map((q) => DropdownMenuItem<int>(
                                      value: q.id,
                                      child: Text(
                                        '${q.quizTitle} (${q.isPublished ? "Published" : "Active"})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) _loadTracking(v);
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_selectedQuizId != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _statusPillTab(
                              label: 'Submitted (${_submissions.length})',
                              isSelected: _activeTab == 'submitted',
                              onTap: () =>
                                  setState(() => _activeTab = 'submitted'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _statusPillTab(
                              label:
                                  'Missing Submissions (${_pendingStudents.length})',
                              isSelected: _activeTab == 'missing',
                              onTap: () =>
                                  setState(() => _activeTab = 'missing'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: (_submissions.isEmpty || _isPublishing)
                              ? null
                              : _publishAllResults,
                          icon: const Icon(Icons.publish_rounded, size: 18),
                          label: Text(
                            _isPublishing
                                ? 'Publishing Results...'
                                : 'Publish All Results',
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                      const Divider(height: 24),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_activeTab == 'submitted') ...[
                        if (_submissions.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No students have submitted this quiz yet.\nOnce students complete the quiz, their scores and violation counts will appear here.',
                              textAlign: TextAlign.center,
                              style:
                                  TextStyle(color: Colors.black54, height: 1.4),
                            ),
                          )
                        else
                          ..._submissions
                              .map((sub) => _buildSubmittedCard(sub)),
                      ] else ...[
                        if (_pendingStudents.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No missing submissions for this quiz.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54),
                            ),
                          )
                        else
                          ..._pendingStudents
                              .map((st) => _buildMissingStudentCard(st)),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusPillTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF635BFF) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(24),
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
    );
  }

  Widget _buildSubmittedCard(ProfStudentSubmission sub) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sub.studentName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: sub.isPublished
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  sub.isPublished ? 'Published' : 'Pending Release',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: sub.isPublished
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Enrollment: ${sub.enrollmentNo}',
            style: const TextStyle(fontSize: 12.5, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Chip(
                label: Text(
                  'Score: ${sub.score} / ${sub.totalMarks}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3730A3),
                  ),
                ),
                backgroundColor: const Color(0xFFEEF2FF),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Chip(
                label: Text(
                  'Violations: ${sub.violations}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: sub.violations > 0
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF15803D),
                  ),
                ),
                backgroundColor: sub.violations > 0
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFDCFCE7),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMissingStudentCard(ProfPendingStudent st) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_empty_rounded,
              color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  st.studentName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  '${st.enrollmentNo} • ${st.email}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          const Chip(
            label: Text(
              'Missing',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}