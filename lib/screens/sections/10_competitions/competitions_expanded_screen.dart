import 'package:flutter/material.dart';
import '../../competitions/competitions_screen.dart';

/// Unified live competitions screen — replaces legacy static/mock competition lists
/// so every navigation path displays real server-backed competitions and rankings.
class CompetitionsExpandedScreen extends StatelessWidget {
  const CompetitionsExpandedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CompetitionsScreen();
  }
}
