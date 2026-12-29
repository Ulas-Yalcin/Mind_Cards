import 'package:flutter/material.dart';

import '../../models/flashcard_model.dart';
import '../deck_screen.dart';

class GermanDeckScreen extends StatelessWidget {
  const GermanDeckScreen({super.key, required this.categoryName});

  final String categoryName;

  @override
  Widget build(BuildContext context) =>
      DeckScreen(language: Language.german, category: categoryName);
}
