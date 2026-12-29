import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/flashcard_model.dart';
import '../services/file_bytes.dart';
import '../services/file_service.dart';

class GameProvider extends ChangeNotifier {
  GameProvider()
    : _box = Hive.box('flashcards_box'),
      _settingsBox = Hive.box('settings_box') {
    _loadFromDatabase();
  }

  final Box _box;
  final Box _settingsBox;
  final Random _random = Random.secure();
  final List<Flashcard> _allCards = [];
  final List<String> _germanCategories = [
    'Teknoloji',
    'Ev Eşyaları',
    'Yiyecekler',
    'Araçlar',
    'Hayvanlar',
    'Eğitim',
    'Fiiller',
    'Sıfatlar',
  ];

  int _idSequence = 0;
  int _correctCount = 0;
  int _totalSwiped = 0;

  List<String> get germanCategories => List.unmodifiable(_germanCategories);
  int get correctCount => _correctCount;
  int get totalSwiped => _totalSwiped;
  bool get isDarkMode => _setting('darkMode', false);
  bool get reverseCards => _setting('reverseCards', false);
  bool get animationsEnabled => _setting('animationsEnabled', true);
  bool get hapticsEnabled => _setting('hapticsEnabled', true);
  bool get showCardStats => _setting('showCardStats', true);
  bool get showCardDates => _setting('showCardDates', true);
  bool get showArticles => _setting('showArticles', true);
  bool get speakOnFlip => _setting('speakOnFlip', false);
  double get textScale =>
      (_settingsBox.get('textScale', defaultValue: 1.0) as num)
          .toDouble()
          .clamp(0.85, 1.3)
          .toDouble();

  List<Flashcard> getCards(Language language, {String? category}) {
    return _allCards
        .where(
          (card) =>
              card.language == language &&
              (category == null || card.category == category),
        )
        .toList();
  }

  bool _setting(String key, bool fallback) =>
      _settingsBox.get(key, defaultValue: fallback) == true;

  bool isDuplicate(String term, Language language) {
    final normalized = _normalizeTerm(term);
    return _allCards.any(
      (card) =>
          card.language == language && _normalizeTerm(card.term) == normalized,
    );
  }

  Future<void> setDarkMode(bool value) => _setSetting('darkMode', value);
  Future<void> setReverseCards(bool value) =>
      _setSetting('reverseCards', value);
  Future<void> setAnimationsEnabled(bool value) =>
      _setSetting('animationsEnabled', value);
  Future<void> setHapticsEnabled(bool value) =>
      _setSetting('hapticsEnabled', value);
  Future<void> setShowCardStats(bool value) =>
      _setSetting('showCardStats', value);
  Future<void> setShowCardDates(bool value) =>
      _setSetting('showCardDates', value);
  Future<void> setShowArticles(bool value) =>
      _setSetting('showArticles', value);
  Future<void> setSpeakOnFlip(bool value) => _setSetting('speakOnFlip', value);

  Future<void> setTextScale(double value) async {
    await _settingsBox.put('textScale', value.clamp(0.85, 1.3));
    notifyListeners();
  }

  Future<void> _setSetting(String key, bool value) async {
    await _settingsBox.put(key, value);
    notifyListeners();
  }

  Future<void> addCategory(String categoryName) async {
    final value = categoryName.trim();
    if (value.isEmpty ||
        _germanCategories.any(
          (category) => category.toLowerCase() == value.toLowerCase(),
        )) {
      return;
    }
    _germanCategories.add(value);
    await _settingsBox.put('germanCategories', _germanCategories);
    notifyListeners();
  }

  Future<bool> addCard({
    required String term,
    required String definition,
    required Language language,
    String? category,
  }) async {
    final cleanTerm = term.trim();
    final cleanDefinition = definition.trim();
    if (cleanTerm.isEmpty ||
        cleanDefinition.isEmpty ||
        isDuplicate(cleanTerm, language)) {
      return false;
    }

    final previousCards = List<Flashcard>.of(_allCards);
    _allCards.add(
      Flashcard(
        id: _newId(),
        term: cleanTerm,
        definition: cleanDefinition,
        language: language,
        category: category,
        article: _articleFromTerm(cleanTerm, language),
        createdAt: DateTime.now(),
      ),
    );
    await _saveCardChanges(previousCards);
    return true;
  }

  Future<void> resetGame() async {
    _correctCount = 0;
    _totalSwiped = 0;
    notifyListeners();
  }

  Future<void> recordAnswer(String cardId, bool known) async {
    final index = _allCards.indexWhere((card) => card.id == cardId);
    if (index < 0) {
      throw StateError('Kart bulunamadı: $cardId');
    }
    final previousCards = List<Flashcard>.of(_allCards);
    final previousCorrectCount = _correctCount;
    final previousTotalSwiped = _totalSwiped;
    final card = _allCards[index];
    _allCards[index] = card.copyWith(
      knownCount: card.knownCount + (known ? 1 : 0),
      unknownCount: card.unknownCount + (known ? 0 : 1),
    );
    _totalSwiped++;
    if (known) _correctCount++;
    try {
      await _saveCardChanges(previousCards);
    } catch (_) {
      _correctCount = previousCorrectCount;
      _totalSwiped = previousTotalSwiped;
      rethrow;
    }
  }

  Future<void> undoAnswer(String cardId, bool known) async {
    final index = _allCards.indexWhere((card) => card.id == cardId);
    if (index < 0) {
      throw StateError('Geri alınacak kart bulunamadı: $cardId');
    }
    final previousCards = List<Flashcard>.of(_allCards);
    final previousCorrectCount = _correctCount;
    final previousTotalSwiped = _totalSwiped;
    final card = _allCards[index];
    _allCards[index] = card.copyWith(
      knownCount: max(0, card.knownCount - (known ? 1 : 0)),
      unknownCount: max(0, card.unknownCount - (known ? 0 : 1)),
    );
    _totalSwiped = max(0, _totalSwiped - 1);
    if (known) _correctCount = max(0, _correctCount - 1);
    try {
      await _saveCardChanges(previousCards);
    } catch (_) {
      _correctCount = previousCorrectCount;
      _totalSwiped = previousTotalSwiped;
      rethrow;
    }
  }

  Future<void> updateFlashcard(
    String id,
    String newTerm,
    String newDefinition,
  ) async {
    final term = newTerm.trim();
    final definition = newDefinition.trim();
    if (term.isEmpty || definition.isEmpty) {
      throw ArgumentError('Kelime ve anlam boş bırakılamaz.');
    }
    final index = _allCards.indexWhere((card) => card.id == id);
    if (index < 0) throw StateError('Düzenlenecek kart bulunamadı.');

    final oldCard = _allCards[index];
    if (_allCards.any(
      (card) =>
          card.id != id &&
          card.language == oldCard.language &&
          _normalizeTerm(card.term) == _normalizeTerm(term),
    )) {
      throw ArgumentError('Bu kelime destede zaten bulunuyor.');
    }
    final previousCards = List<Flashcard>.of(_allCards);
    _allCards[index] = Flashcard(
      id: oldCard.id,
      term: term,
      definition: definition,
      language: oldCard.language,
      category: oldCard.category,
      article: _articleFromTerm(term, oldCard.language),
      createdAt: oldCard.createdAt,
      knownCount: oldCard.knownCount,
      unknownCount: oldCard.unknownCount,
      isFavorite: oldCard.isFavorite,
    );
    await _saveCardChanges(previousCards);
  }

  Future<void> toggleFavorite(String id) async {
    final index = _allCards.indexWhere((card) => card.id == id);
    if (index < 0) throw StateError('Kart bulunamadı: $id');
    final previousCards = List<Flashcard>.of(_allCards);
    _allCards[index] = _allCards[index].copyWith(
      isFavorite: !_allCards[index].isFavorite,
    );
    await _saveCardChanges(previousCards);
  }

  Future<void> setFavorites(List<String> ids, bool isFavorite) async {
    final previousCards = List<Flashcard>.of(_allCards);
    final selected = ids.toSet();
    for (var index = 0; index < _allCards.length; index++) {
      if (selected.contains(_allCards[index].id)) {
        _allCards[index] = _allCards[index].copyWith(isFavorite: isFavorite);
      }
    }
    await _saveCardChanges(previousCards);
  }

  Future<List<Flashcard>> deleteFlashcards(List<String> ids) async {
    final previousCards = List<Flashcard>.of(_allCards);
    final selected = ids.toSet();
    final deleted = _allCards
        .where((card) => selected.contains(card.id))
        .toList();
    _allCards.removeWhere((card) => selected.contains(card.id));
    if (deleted.isNotEmpty) {
      await _saveCardChanges(previousCards);
    }
    return deleted;
  }

  Future<void> restoreFlashcards(List<Flashcard> cards) async {
    final previousCards = List<Flashcard>.of(_allCards);
    final existingIds = _allCards.map((card) => card.id).toSet();
    _allCards.addAll(
      cards.where(
        (card) =>
            existingIds.add(card.id) && !isDuplicate(card.term, card.language),
      ),
    );
    if (_allCards.length != previousCards.length) {
      await _saveCardChanges(previousCards);
    }
  }

  Future<ImportPreview?> pickImportPreview({
    required Language language,
    String? category,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['txt', 'pdf', 'docx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    if (file.size > FileService.maxFileSizeBytes) {
      throw const FormatException('Dosya boyutu 20 MB sınırını aşıyor.');
    }
    final bytes = file.bytes ?? await readPlatformFile(file);
    final extension = file.extension?.toLowerCase() ?? '';
    final text = FileService.extractText(extension, bytes);
    return FileService.previewText(
      fileName: file.name,
      text: text,
      language: language,
      category: category,
      isDuplicate: (term) => isDuplicate(term, language),
      createId: _newId,
    );
  }

  Future<int> importCards(List<Flashcard> cards) async {
    final additions = cards
        .where((card) => !isDuplicate(card.term, card.language))
        .toList();
    if (additions.isEmpty) return 0;
    final previousCards = List<Flashcard>.of(_allCards);
    _allCards.addAll(additions);
    await _saveCardChanges(previousCards);
    return additions.length;
  }

  Uint8List createBackup({List<String>? cardIds}) {
    final selectedIds = cardIds?.toSet();
    final cards = _allCards
        .where((card) => selectedIds == null || selectedIds.contains(card.id))
        .map((card) => card.toMap())
        .toList();
    final backup = {
      'format': 'mind_cards_backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'cards': cards,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(backup)));
  }

  Future<int> restoreBackup(List<int> bytes) async {
    if (bytes.length > FileService.maxFileSizeBytes) {
      throw const FormatException('Yedek dosyası 20 MB sınırını aşıyor.');
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map ||
        decoded['format'] != 'mind_cards_backup' ||
        decoded['version'] != 1 ||
        decoded['cards'] is! List) {
      throw const FormatException('Yedek dosyasının biçimi tanınmıyor.');
    }

    final parsed = <Flashcard>[];
    for (final entry in decoded['cards'] as List) {
      if (entry is! Map) {
        throw const FormatException('Yedekte geçersiz kart verisi var.');
      }
      final card = Flashcard.fromMap(entry);
      if (card.id.isEmpty ||
          card.term.trim().isEmpty ||
          card.definition.trim().isEmpty) {
        throw const FormatException('Yedekte boş veya eksik kart var.');
      }
      parsed.add(card);
    }

    final knownIds = _allCards.map((card) => card.id).toSet();
    final previousCards = List<Flashcard>.of(_allCards);
    var restored = 0;
    for (final card in parsed) {
      if (isDuplicate(card.term, card.language)) continue;
      final id = knownIds.add(card.id) ? card.id : _newId();
      knownIds.add(id);
      _allCards.add(
        Flashcard(
          id: id,
          term: card.term,
          definition: card.definition,
          language: card.language,
          category: card.category,
          article: card.article,
          createdAt: card.createdAt,
          knownCount: card.knownCount,
          unknownCount: card.unknownCount,
          isFavorite: card.isFavorite,
        ),
      );
      restored++;
    }
    if (restored > 0) {
      await _saveCardChanges(previousCards);
    }
    return restored;
  }

  void _loadFromDatabase() {
    final savedCategories = _settingsBox.get('germanCategories');
    if (savedCategories is List) {
      _germanCategories
        ..clear()
        ..addAll(savedCategories.whereType<String>());
    }

    final savedData = _box.get('cards');
    if (savedData is List) {
      for (final entry in savedData) {
        if (entry is Map) _allCards.add(Flashcard.fromMap(entry));
      }
    } else {
      _allCards.addAll(_defaultCards());
    }
    notifyListeners();
  }

  Future<void> _saveToDatabase() async {
    await _box.put('cards', _allCards.map((card) => card.toMap()).toList());
  }

  Future<void> _saveCardChanges(List<Flashcard> previousCards) async {
    try {
      await _saveToDatabase();
    } catch (_) {
      _allCards
        ..clear()
        ..addAll(previousCards);
      rethrow;
    }
    notifyListeners();
  }

  List<Flashcard> _defaultCards() => [
    Flashcard(
      id: 'e1',
      term: 'Algorithm',
      definition: 'Algoritma',
      language: Language.english,
      createdAt: DateTime.now(),
    ),
    Flashcard(
      id: 'g1',
      term: 'Der Computer',
      definition: 'Bilgisayar',
      language: Language.german,
      article: 'der',
      category: 'Teknoloji',
      createdAt: DateTime.now(),
    ),
  ];

  String _newId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    return '$timestamp-${_idSequence++}-${_random.nextInt(1 << 32)}';
  }

  static String _normalizeTerm(String term) =>
      term.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String? _articleFromTerm(String term, Language language) {
    if (language != Language.german) return null;
    final firstWord = term.trim().split(RegExp(r'\s+')).first.toLowerCase();
    return const {'der', 'die', 'das'}.contains(firstWord) ? firstWord : null;
  }
}
