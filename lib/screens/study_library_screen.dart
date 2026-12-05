// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import 'flashcards_screen.dart';
import 'quiz_screen.dart';

/// Opens the study screen that belongs to a tool name: flashcards ("Flipcards"
/// or "Flashcards") or quizzes.
class StudyLibraryScreen extends StatelessWidget {
  const StudyLibraryScreen({
    required this.tool,
    required this.store,
    required this.onBack,
    this.initialSetId,
    super.key,
  });

  final String tool;
  final LocalLearningStore store;
  final VoidCallback onBack;
  final String? initialSetId;

  bool get _isFlashcards {
    final name = tool.toLowerCase();
    return name.contains('flip') || name.contains('flash');
  }

  @override
  Widget build(BuildContext context) => _isFlashcards
      ? FlashcardsScreen(
          store: store,
          onBack: onBack,
          initialSetId: initialSetId,
        )
      : QuizScreen(store: store, onBack: onBack, initialSetId: initialSetId);
}
