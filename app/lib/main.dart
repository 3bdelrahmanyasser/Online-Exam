import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_router.dart';
import 'screens/login_screen.dart';
import 'session.dart';
import 'theme.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => Session()..load(),
      child: const ExamApp(),
    ),
  );
}

class ExamApp extends StatelessWidget {
  const ExamApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return MaterialApp(
      title: 'Online Exams',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: session.loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : session.loggedIn
              ? const HomeRouter()
              : const LoginScreen(),
    );
  }
}