import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:kelime_ezber_app/models/flashcard_model.dart';
import 'package:kelime_ezber_app/providers/game_provider.dart';
import 'package:kelime_ezber_app/screens/deck_screen.dart';
import 'package:provider/provider.dart';

void main() {
  late Directory directory;
  late Box cardsBox;
  late Box settingsBox;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('mind-cards-test-');
    Hive.init(directory.path);
    cardsBox = await Hive.openBox('flashcards_box');
    settingsBox = await Hive.openBox('settings_box');
  });

  setUp(() async {
    await cardsBox.clear();
    await settingsBox.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('answers and undo update persisted per-card statistics', () async {
    final provider = GameProvider();

    await provider.recordAnswer('e1', true);
    expect(provider.totalSwiped, 1);
    expect(provider.correctCount, 1);
    expect(provider.getCards(Language.english).single.knownCount, 1);

    await provider.undoAnswer('e1', true);
    expect(provider.totalSwiped, 0);
    expect(provider.correctCount, 0);
    expect(provider.getCards(Language.english).single.knownCount, 0);

    final reloaded = GameProvider();
    expect(reloaded.getCards(Language.english).single.knownCount, 0);
    provider.dispose();
    reloaded.dispose();
  });

  test('backup restores favorites, card dates, and learning counts', () async {
    final provider = GameProvider();
    await provider.toggleFavorite('e1');
    await provider.recordAnswer('e1', false);
    final backup = provider.createBackup();

    await cardsBox.put('cards', <Map<String, dynamic>>[]);
    final restoredProvider = GameProvider();
    final restoredCount = await restoredProvider.restoreBackup(backup);
    final restoredCard = restoredProvider
        .getCards(Language.english)
        .singleWhere((card) => card.id == 'e1');

    expect(restoredCount, 2);
    expect(restoredCard.isFavorite, isTrue);
    expect(restoredCard.unknownCount, 1);
    expect(restoredCard.createdAt, isNotNull);

    provider.dispose();
    restoredProvider.dispose();
  });

  test('preferences remain available after recreating the provider', () async {
    final provider = GameProvider();
    await provider.setDarkMode(true);
    await provider.setReverseCards(true);

    final reloaded = GameProvider();
    expect(reloaded.isDarkMode, isTrue);
    expect(reloaded.reverseCards, isTrue);

    provider.dispose();
    reloaded.dispose();
  });

  testWidgets('a card cannot move before flipped, then can be swiped', (
    tester,
  ) async {
    final provider = _MemoryGameProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<GameProvider>.value(
        value: provider,
        child: const MaterialApp(home: DeckScreen(language: Language.english)),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    await tester.tap(find.byTooltip('Çalışmaya başla'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );

    expect(find.text('Önce kartı çevir'), findsNothing);
    expect(find.text('Biliyorum'), findsNothing);
    expect(find.text('Tekrar et'), findsNothing);
    expect(find.byTooltip('Kartları yeniden karıştır'), findsOneWidget);
    expect(find.text('Toplam 0'), findsOneWidget);
    expect(find.text('Doğru 0'), findsOneWidget);
    expect(find.text('Yanlış 0'), findsOneWidget);

    await tester.tap(find.byTooltip('Kartları yeniden karıştır'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(provider.totalSwiped, 0);

    final cardText = find.text('Algorithm');
    final cardPosition = tester.getTopLeft(cardText);
    final gesture = await tester.startGesture(tester.getCenter(cardText));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(find.text('Önce kartı çevir'), findsOneWidget);
    expect(tester.getTopLeft(cardText), cardPosition);
    expect(provider.totalSwiped, 0);
    await gesture.up();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(find.text('Önce kartı çevir'), findsNothing);

    await tester.tap(find.text('Algorithm'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(find.text('Algoritma'), findsOneWidget);
    await tester.drag(find.text('Algoritma'), const Offset(300, 0));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );

    expect(provider.totalSwiped, 1);
    expect(find.text('Toplam 1'), findsOneWidget);
    expect(find.text('Doğru 1'), findsOneWidget);
    expect(find.text('Yanlış 0'), findsOneWidget);
    expect(find.text('Tur tamamlandı'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });
}

class _MemoryGameProvider extends GameProvider {
  final _card = Flashcard(
    id: 'memory-card',
    term: 'Algorithm',
    definition: 'Algoritma',
    language: Language.english,
  );
  int _known = 0;
  int _swiped = 0;

  @override
  bool get hapticsEnabled => false;

  @override
  int get correctCount => _known;

  @override
  int get totalSwiped => _swiped;

  @override
  List<Flashcard> getCards(Language language, {String? category}) =>
      language == Language.english ? [_card] : [];

  @override
  Future<void> resetGame() async {
    _known = 0;
    _swiped = 0;
    notifyListeners();
  }

  @override
  Future<void> recordAnswer(String cardId, bool known) async {
    _swiped++;
    if (known) _known++;
    notifyListeners();
  }
}
