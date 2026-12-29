import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kelime_ezber_app/models/flashcard_model.dart';
import 'package:kelime_ezber_app/services/file_service.dart';
import 'package:kelime_ezber_app/utils/theme_helper.dart';
import 'package:kelime_ezber_app/widgets/flashcard_widget.dart';

void main() {
  group('Flashcard', () {
    test('round-trips the study metadata and reads legacy cards', () {
      final createdAt = DateTime(2026, 10, 12);
      final card = Flashcard(
        id: 'card-1',
        term: 'der Tisch',
        definition: 'masa',
        language: Language.german,
        article: 'der',
        createdAt: createdAt,
        knownCount: 3,
        unknownCount: 2,
        isFavorite: true,
      );

      final restored = Flashcard.fromMap(card.toMap());
      final legacy = Flashcard.fromMap({
        'id': 'legacy',
        'term': 'word',
        'definition': 'kelime',
        'language': 'english',
      });

      expect(restored.createdAt, createdAt);
      expect(restored.knownCount, 3);
      expect(restored.unknownCount, 2);
      expect(restored.isFavorite, isTrue);
      expect(legacy.createdAt, isNull);
      expect(legacy.knownCount, 0);
      expect(legacy.unknownCount, 0);
    });

    testWidgets('flips the card and reports the new side', (tester) async {
      var isFlipped = false;
      final card = Flashcard(
        id: 'card-1',
        term: 'hello',
        definition: 'merhaba',
        language: Language.english,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 480,
              child: FlashcardWidget(
                card: card,
                onFlipChanged: (value) => isFlipped = value,
              ),
            ),
          ),
        ),
      );

      expect(find.text('hello'), findsOneWidget);
      await tester.tap(find.text('hello'));
      await tester.pumpAndSettle();

      expect(find.text('merhaba'), findsOneWidget);
      expect(isFlipped, isTrue);
    });

    testWidgets('colors the German term by article on either card side', (
      tester,
    ) async {
      final card = Flashcard(
        id: 'german-card',
        term: 'die Blume',
        definition: 'çiçek',
        language: Language.german,
        article: 'die',
      );

      Widget buildCard({required bool reverseSides}) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 480,
            child: FlashcardWidget(card: card, reverseSides: reverseSides),
          ),
        ),
      );

      await tester.pumpWidget(buildCard(reverseSides: false));
      expect(
        tester.widget<Text>(find.text('die Blume')).style!.color,
        ThemeHelper.getArticleColor('die'),
      );

      await tester.pumpWidget(buildCard(reverseSides: true));
      await tester.tap(find.text('çiçek'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('die Blume')).style!.color,
        ThemeHelper.getArticleColor('die'),
      );
    });
  });

  test('import preview separates malformed and duplicate rows', () {
    final preview = FileService.previewText(
      fileName: 'words.txt',
      text: 'hello=merhaba\nbroken row\nhello=selam',
      language: Language.english,
      category: null,
      isDuplicate: (term) => term == 'hello',
      createId: () => 'new-id',
    );

    expect(preview.cards, hasLength(0));
    expect(preview.duplicates, hasLength(2));
    expect(preview.issues, hasLength(1));
    expect(preview.issues.single.lineNumber, 2);
  });
}
