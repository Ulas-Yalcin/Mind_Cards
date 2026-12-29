import 'package:flutter/material.dart';

import '../../models/flashcard_model.dart';
import '../deck_screen.dart';

class EnglishDeckScreen extends StatelessWidget {
  const EnglishDeckScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const DeckScreen(language: Language.english);
}
