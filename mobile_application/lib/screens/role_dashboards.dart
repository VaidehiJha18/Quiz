import 'package:flutter/material.dart';
import '../models/student_quiz_models.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'professor_portal_screen.dart';
import 'student_portal_screen.dart';

class RoleDashboardScreen extends StatelessWidget {
  final String userName;
  final String role;
  final String? studentId;
  final String? authToken;
  final String? cookieHeader;
  final Map<String, dynamic>? userJson;

  const RoleDashboardScreen({
    super.key,
    required this.userName,
    required this.role,
    this.studentId,
    this.authToken,
    this.cookieHeader,
    this.userJson,
  });

  Future<void> _handleLogout(BuildContext context) async {
    await AuthService().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalizedRole = role.toLowerCase().trim();

    if (normalizedRole == 'student') {
      final resolvedStudentId = (studentId != null && studentId!.isNotEmpty)
          ? studentId!
          : (userJson?['id'] ??
                  userJson?['user_id'] ??
                  userJson?['student_id'] ??
                  userName)
              .toString();

      final initialProfile = StudentProfile(
        id: resolvedStudentId,
        name: userName,
        enrollmentNo: (userJson?['enrollment_no'] ??
                userJson?['enrollmentNo'] ??
                'N/A')
            .toString(),
        email: (userJson?['email'] ?? '').toString(),
        division: (userJson?['division'] ?? userJson?['div'] ?? '').toString(),
      );

      return StudentPortalScreen(
        studentId: resolvedStudentId,
        userName: userName,
        authToken: authToken,
        cookieHeader: cookieHeader,
        initialProfile: initialProfile,
        onLogout: () => _handleLogout(context),
      );
    }

    if (normalizedRole == 'professor') {
      return ProfessorPortalScreen(userName: userName);
    }

    final roleTitle = role.isNotEmpty
        ? role[0].toUpperCase() + role.substring(1)
        : 'User';

    return Scaffold(
      appBar: AppBar(
        title: Text('$roleTitle Portal'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () => _handleLogout(context),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.verified_user, size: 72, color: Colors.indigo),
              const SizedBox(height: 16),
              Text(
                'Welcome, $userName!',
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Chip(
                label: Text('Logged in as: $roleTitle'),
                backgroundColor: Colors.indigo.shade50,
              ),
              const SizedBox(height: 24),
              const Text(
                'Admin Mobile Portal will be connected in Stage 4B!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}