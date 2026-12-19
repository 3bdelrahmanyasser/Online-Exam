import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import 'admin_home.dart';
import 'student_home.dart';
import 'teacher_home.dart';

/// Opens the right home screen for the user's role.
class HomeRouter extends StatelessWidget {
  const HomeRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    switch (session.role) {
      case 'admin':
        return const AdminHome();
      case 'teacher':
        return const TeacherHome();
      case 'student':
        return const StudentHome();
      default:
        return Scaffold(
          appBar: AppBar(
            title: const Text('Online Exams'),
            actions: [
              IconButton(
                tooltip: 'Log out',
                icon: const Icon(Icons.logout),
                onPressed: () => session.logout(),
              ),
            ],
          ),
          body: const Center(child: Text('Unknown role')),
        );
    }
  }
}