import 'package:flutter/material.dart';
import '../../services/professor_service.dart';

class HierarchyFilterCard extends StatelessWidget {
  final List<ProfCourseMapping> mappings;
  final String? selectedSchool;
  final String? selectedProgram;
  final String? selectedDepartment;
  final String? selectedSemester;
  final int? selectedCourseId;
  final ValueChanged<String?> onSchoolChanged;
  final ValueChanged<String?> onProgramChanged;
  final ValueChanged<String?> onDepartmentChanged;
  final ValueChanged<String?> onSemesterChanged;
  final ValueChanged<int?> onCourseChanged;
  final Widget? footerWidget;

  const HierarchyFilterCard({
    super.key,
    required this.mappings,
    required this.selectedSchool,
    required this.selectedProgram,
    required this.selectedDepartment,
    required this.selectedSemester,
    required this.selectedCourseId,
    required this.onSchoolChanged,
    required this.onProgramChanged,
    required this.onDepartmentChanged,
    required this.onSemesterChanged,
    required this.onCourseChanged,
    this.footerWidget,
  });

  @override
  Widget build(BuildContext context) {
    final schools = mappings.map((m) => m.schoolName).toSet().toList();

    final programs = mappings
        .where((m) => selectedSchool == null || m.schoolName == selectedSchool)
        .map((m) => m.programName)
        .toSet()
        .toList();

    final departments = mappings
        .where((m) =>
            (selectedSchool == null || m.schoolName == selectedSchool) &&
            (selectedProgram == null || m.programName == selectedProgram))
        .map((m) => m.departmentName)
        .toSet()
        .toList();

    final semesters = mappings
        .where((m) =>
            (selectedSchool == null || m.schoolName == selectedSchool) &&
            (selectedProgram == null || m.programName == selectedProgram) &&
            (selectedDepartment == null ||
                m.departmentName == selectedDepartment))
        .map((m) => m.semesterName)
        .toSet()
        .toList();

    final seenCourseIds = <int>{};
    final courses = mappings.where((m) {
      final matchesParent =
          (selectedSchool == null || m.schoolName == selectedSchool) &&
              (selectedProgram == null || m.programName == selectedProgram) &&
              (selectedDepartment == null ||
                  m.departmentName == selectedDepartment) &&
              (selectedSemester != null && m.semesterName == selectedSemester);
      if (!matchesParent) return false;
      if (seenCourseIds.contains(m.courseId)) return false;
      seenCourseIds.add(m.courseId);
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFC4B5FD), Color(0xFF93C5FD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF635BFF).withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Filter Options',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 16),
            _buildLabeledStringDropdown(
              label: 'Select School:',
              hint: 'Select a school',
              value: schools.contains(selectedSchool) ? selectedSchool : null,
              items: schools,
              onChanged: onSchoolChanged,
            ),
            const SizedBox(height: 12),
            _buildLabeledStringDropdown(
              label: 'Select Program:',
              hint: 'Select a program',
              value:
                  programs.contains(selectedProgram) ? selectedProgram : null,
              items: programs,
              onChanged: onProgramChanged,
            ),
            const SizedBox(height: 12),
            _buildLabeledStringDropdown(
              label: 'Select Department:',
              hint: 'Select a department',
              value: departments.contains(selectedDepartment)
                  ? selectedDepartment
                  : null,
              items: departments,
              onChanged: onDepartmentChanged,
            ),
            const SizedBox(height: 12),
            _buildLabeledStringDropdown(
              label: 'Select Semester:',
              hint: 'Select a semester',
              value: semesters.contains(selectedSemester)
                  ? selectedSemester
                  : null,
              items: semesters,
              highlightUnselected: true,
              onChanged: onSemesterChanged,
            ),
            const SizedBox(height: 12),
            _buildLabeledCourseDropdown(
              label: 'Select Course:',
              hint: selectedSemester == null
                  ? 'Select a semester first'
                  : 'Select a course',
              value: courses.any((c) => c.courseId == selectedCourseId)
                  ? selectedCourseId
                  : null,
              courses: courses,
              enabled: selectedSemester != null,
              onChanged: onCourseChanged,
            ),
            if (footerWidget != null) ...[
              const SizedBox(height: 16),
              footerWidget!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLabeledStringDropdown({
    required String label,
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    bool highlightUnselected = false,
  }) {
    final needsSelection = highlightUnselected && value == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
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
            color: items.isEmpty ? const Color(0xFFF1F5F9) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: needsSelection
                  ? const Color(0xFF818CF8)
                  : const Color(0xFFCBD5E1),
              width: needsSelection ? 1.4 : 1.0,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Color(0xFF475569),
              ),
              hint: Text(
                hint,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF94A3B8),
                ),
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              items: items
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: items.isEmpty ? null : onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLabeledCourseDropdown({
    required String label,
    required String hint,
    required int? value,
    required List<ProfCourseMapping> courses,
    required bool enabled,
    required ValueChanged<int?> onChanged,
  }) {
    final needsSelection = enabled && value == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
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
            color: !enabled ? const Color(0xFFF1F5F9) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: needsSelection
                  ? const Color(0xFF818CF8)
                  : const Color(0xFFCBD5E1),
              width: needsSelection ? 1.4 : 1.0,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: value,
              isExpanded: true,
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: enabled
                    ? const Color(0xFF475569)
                    : const Color(0xFF94A3B8),
              ),
              hint: Text(
                hint,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF94A3B8),
                ),
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF0F172A),
              ),
              items: courses
                  .map(
                    (c) => DropdownMenuItem<int>(
                      value: c.courseId,
                      child: Text(c.courseName, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ),
      ],
    );
  }
}