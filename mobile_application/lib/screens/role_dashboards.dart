import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'professor_portal_screen.dart';
import 'student_portal_screen.dart';

class RoleDashboardScreen extends StatelessWidget {
  final String userName;
  final String role;

  const RoleDashboardScreen({
    super.key,
    required this.userName,
    required this.role,
  });

  Future<void> _handleLogout(BuildContext context) async {
    await AuthService().logout();
    if (!context.mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalizedRole = role.toLowerCase();

    if (normalizedRole == 'student') {
      return StudentPortalScreen(userName: userName);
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