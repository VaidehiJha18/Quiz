import 'package:flutter/material.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const QuizMobileApp());
}

class QuizMobileApp extends StatelessWidget {
  const QuizMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GSFCU Quiz App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}