import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/professor_service.dart';

class ProfAnalyticsPage extends StatefulWidget {
  final List<ProfCourseMapping> mappings;
  final List<ProfQuizItem> quizzes;
  final int questionBankCount;

  const ProfAnalyticsPage({
    super.key,
    required this.mappings,
    required this.quizzes,
    required this.questionBankCount,
  });

  @override
  State<ProfAnalyticsPage> createState() => _ProfAnalyticsPageState();
}

class _ProfAnalyticsPageState extends State<ProfAnalyticsPage> {
  final _profService = ProfessorService();

  bool _loadingMeta = true;
  bool _loadingReport = false;
  bool _exportingCsv = false;

  List<ProfAnalyticsCourseOption> _courseOptions = [];
  int? _selectedCourseId;
  int? _selectedDivisionId;
  int? _selectedQuizId;

  ProfAnalyticsReport? _report;

  @override
  void initState() {
    super.initState();
    _loadInitialAnalytics();
  }

  Future<void> _loadInitialAnalytics() async {
    setState(() => _loadingMeta = true);
    final initial = await _profService.fetchDetailedAnalytics();
    if (!mounted) return;

    List<ProfAnalyticsCourseOption> courses = initial?.availableCourses ?? [];
    if (courses.isEmpty && widget.mappings.isNotEmpty) {
      final seen = <int>{};
      courses = widget.mappings
          .where((m) => seen.add(m.courseId))
          .map((m) => ProfAnalyticsCourseOption(
                courseId: m.courseId,
                courseName: m.courseName,
                divisions: [],
                quizzes: [],
              ))
          .toList();
    }

    setState(() {
      _loadingMeta = false;
      _courseOptions = courses;
      _report = initial;
    });
  }

  ProfAnalyticsCourseOption? get _activeCourse {
    if (_selectedCourseId == null) return null;
    for (final c in _courseOptions) {
      if (c.courseId == _selectedCourseId) return c;
    }
    return null;
  }

  List<ProfAnalyticsDivisionOption> get _activeDivisions =>
      _activeCourse?.divisions ?? [];

  List<ProfAnalyticsQuizOption> get _activeQuizzes {
    final course = _activeCourse;
    if (course == null) return [];
    if (_selectedDivisionId != null) {
      for (final d in course.divisions) {
        if (d.divisionId == _selectedDivisionId && d.quizzes.isNotEmpty) {
          return d.quizzes;
        }
      }
    }
    return course.quizzes;
  }

  Future<void> _onCourseChanged(int? courseId) async {
    setState(() {
      _selectedCourseId = courseId;
      _selectedDivisionId = null;
      _selectedQuizId = null;
    });

    if (courseId != null && _activeDivisions.isEmpty) {
      final fetchedDivs = await _profService.fetchDivisions(courseId);
      if (!mounted) return;
      final mappedDivs = fetchedDivs
          .map((d) => ProfAnalyticsDivisionOption(
                divisionId: d.id,
                divisionName: d.divisionName.toLowerCase().startsWith('division')
                    ? d.divisionName
                    : 'Division ${d.divisionName}',
                quizzes: [],
              ))
          .toList();
      setState(() {
        _courseOptions = _courseOptions.map((c) {
          if (c.courseId != courseId) return c;
          return ProfAnalyticsCourseOption(
            courseId: c.courseId,
            courseName: c.courseName,
            divisions: mappedDivs,
            quizzes: c.quizzes,
          );
        }).toList();
      });
    }
  }

  Future<void> _onDivisionChanged(int? divisionId) async {
    setState(() {
      _selectedDivisionId = divisionId;
      _selectedQuizId = null;
    });
    await _fetchFilteredReport();
  }

  Future<void> _onQuizChanged(int? quizId) async {
    setState(() => _selectedQuizId = quizId);
    await _fetchFilteredReport();
  }

  Future<void> _fetchFilteredReport() async {
    if (_selectedCourseId == null || _selectedDivisionId == null) return;
    setState(() => _loadingReport = true);
    final rep = await _profService.fetchDetailedAnalytics(
      courseId: _selectedCourseId,
      divisionId: _selectedDivisionId,
      quizId: _selectedQuizId,
    );
    if (!mounted) return;
    setState(() {
      _loadingReport = false;
      if (rep != null) _report = rep;
    });
  }

  Future<void> _handleExportCsv() async {
    setState(() => _exportingCsv = true);
    final csv = await _profService.exportStudentMarksCsv(
      courseId: _selectedCourseId,
      divisionId: _selectedDivisionId,
      quizId: _selectedQuizId,
    );
    if (!mounted) return;
    setState(() => _exportingCsv = false);

    if (csv.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('No student marks available to export for this filter.'),
        ),
      );
      return;
    }

    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content:
            Text('CSV Marks copied to clipboard! Paste into Excel/Sheets.'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Color _parseHexColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    }
    return const Color(0xFF635BFF);
  }

  @override
  Widget build(BuildContext context) {
    final divisions = _activeDivisions;
    final quizzes = _activeQuizzes;
    final hasSelection =
        _selectedCourseId != null && _selectedDivisionId != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        title: const Text('Performance Analytics'),
        backgroundColor: const Color(0xFF2D244C),
        foregroundColor: Colors.white,
        actions: [
          if (hasSelection)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh Analytics',
              onPressed: _fetchFilteredReport,
            ),
        ],
      ),
      body: _loadingMeta
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                if (hasSelection) {
                  await _fetchFilteredReport();
                } else {
                  await _loadInitialAnalytics();
                }
              },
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
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Performance Analytics',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed:
                                  _exportingCsv ? null : _handleExportCsv,
                              icon:
                                  const Icon(Icons.download_rounded, size: 16),
                              label: Text(
                                _exportingCsv
                                    ? 'Exporting...'
                                    : 'Export CSV Marks',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF52B788),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 22),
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
                              value: _courseOptions
                                      .any((c) => c.courseId == _selectedCourseId)
                                  ? _selectedCourseId
                                  : null,
                              isExpanded: true,
                              icon:
                                  const Icon(Icons.keyboard_arrow_down_rounded),
                              hint: const Text('-- Select Subject --'),
                              items: _courseOptions
                                  .map((c) => DropdownMenuItem<int>(
                                        value: c.courseId,
                                        child: Text(
                                          c.courseName,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: _onCourseChanged,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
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
                              value: divisions.any(
                                      (d) => d.divisionId == _selectedDivisionId)
                                  ? _selectedDivisionId
                                  : null,
                              isExpanded: true,
                              icon:
                                  const Icon(Icons.keyboard_arrow_down_rounded),
                              hint: const Text('-- Select Division --'),
                              items: divisions
                                  .map((d) => DropdownMenuItem<int>(
                                        value: d.divisionId,
                                        child: Text(d.divisionName),
                                      ))
                                  .toList(),
                              onChanged: _selectedCourseId == null
                                  ? null
                                  : _onDivisionChanged,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          '3. SELECT QUIZ',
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
                            color: !hasSelection
                                ? const Color(0xFFF1F5F9)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: quizzes
                                      .any((q) => q.quizId == _selectedQuizId)
                                  ? _selectedQuizId
                                  : null,
                              isExpanded: true,
                              icon:
                                  const Icon(Icons.keyboard_arrow_down_rounded),
                              hint: const Text('All Quizzes'),
                              items: [
                                const DropdownMenuItem<int>(
                                  value: null,
                                  child: Text('All Quizzes'),
                                ),
                                ...quizzes.map((q) => DropdownMenuItem<int>(
                                      value: q.quizId,
                                      child: Text(
                                        q.quizTitle,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )),
                              ],
                              onChanged: !hasSelection ? null : _onQuizChanged,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!hasSelection)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 34),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Text(
                        'Please select a subject and division to view performance analytics.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    )
                  else if (_loadingReport || _report == null)
                    const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    _buildReportBody(_report!),
                ],
              ),
            ),
    );
  }

  Widget _buildReportBody(ProfAnalyticsReport report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _metricCard(
                title: 'Student Turnout',
                value: report.turnoutDisplay,
                accent: const Color(0xFF635BFF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                title: 'Class Average',
                value: '${report.averageScore.toStringAsFixed(1)} / 10',
                accent: const Color(0xFF10B981),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                title: 'Avg Time Taken',
                value: report.avgDurationFormatted,
                accent: const Color(0xFF0EA5E9),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                title: 'Needs Support (<50%)',
                value: '${report.atRiskCount} Students',
                accent: const Color(0xFFEF4444),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _inlineStat('Quizzes', '${report.totalQuizzes}'),
              _inlineStat('Submissions', '${report.totalAttempts}'),
              _inlineStat('Highest', report.highestScore.toStringAsFixed(1)),
              _inlineStat('Lowest', report.lowestScore.toStringAsFixed(1)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Grade Distribution',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 12),
              ...report.gradeDistribution.map((bucket) {
                final ratio = report.distributionTotal > 0
                    ? (bucket.count / report.distributionTotal).clamp(0.0, 1.0)
                    : 0.0;
                final barColor = _parseHexColor(bucket.colorHex);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            bucket.label.isNotEmpty
                                ? bucket.label
                                : bucket.bracket,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                          Text(
                            '${bucket.count}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: const Color(0xFFF1F5F9),
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        if (report.toughestQuestion != null ||
            report.easiestQuestion != null) ...[
          const SizedBox(height: 14),
          if (report.toughestQuestion != null)
            _questionInsightCard(
              badge: 'Toughest Question',
              badgeBg: const Color(0xFFFEE2E2),
              badgeFg: const Color(0xFFB91C1C),
              insight: report.toughestQuestion!,
            ),
          if (report.easiestQuestion != null) ...[
            const SizedBox(height: 10),
            _questionInsightCard(
              badge: 'Easiest Question',
              badgeBg: const Color(0xFFDCFCE7),
              badgeFg: const Color(0xFF15803D),
              insight: report.easiestQuestion!,
            ),
          ],
        ],
        if (report.progression.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Quiz-over-Quiz Progression',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                ...report.progression.map((p) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFFEDE9FE),
                        child: Text(
                          p.shortLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF635BFF),
                          ),
                        ),
                      ),
                      title: Text(
                        p.quizTitle,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${p.attemptCount} attempts • High: ${p.highestScore.toStringAsFixed(1)} • Low: ${p.lowestScore.toStringAsFixed(1)}',
                      ),
                      trailing: Text(
                        'Avg ${p.averageScore.toStringAsFixed(1)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    )),
              ],
            ),
          ),
        ],
        if (report.studentsNeedingSupport.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Students Needing Support (< 50%)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB91C1C),
                  ),
                ),
                const SizedBox(height: 10),
                ...report.studentsNeedingSupport.map((st) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${st.name} (${st.enrollmentNo})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(st.detailText),
                      trailing: Chip(
                        label: Text(
                          st.score.toStringAsFixed(1),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                        backgroundColor: const Color(0xFFFEE2E2),
                        visualDensity: VisualDensity.compact,
                      ),
                    )),
              ],
            ),
          ),
        ],
        if (report.recentActivity.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recent Submissions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                ...report.recentActivity.map((act) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${act.name} (${act.enrollmentNo})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${act.quizTitle} • ${act.submitTime}'),
                      trailing: Text(
                        act.totalScore.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _metricCard({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _inlineStat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
        ),
      ],
    );
  }

  Widget _questionInsightCard({
    required String badge,
    required Color badgeBg,
    required Color badgeFg,
    required ProfQuestionInsight insight,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: badgeFg,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Unit ${insight.unit} • ${insight.correctPct.toStringAsFixed(0)}% correct (${insight.correctCount}/${insight.totalResponses})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF475569),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            insight.questionText,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}