import 'package:flutter/material.dart';

import 'screens/redaction_home_screen.dart';

void main() {
  runApp(const RedactionReviewApp());
}

class RedactionReviewApp extends StatelessWidget {
  const RedactionReviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Notice Redaction Review',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E40AF),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const RedactionHomeScreen(),
    );
  }
}
