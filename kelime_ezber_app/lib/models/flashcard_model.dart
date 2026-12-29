// lib/models/flashcard_model.dart

enum Language { english, german }

class Flashcard {
  final String id;
  final String term;
  final String definition;
  final Language language;
  final String? category;
  final String? article;
  final DateTime? createdAt;
  final int knownCount;
  final int unknownCount;
  final bool isFavorite;

  const Flashcard({
    required this.id,
    required this.term,
    required this.definition,
    required this.language,
    this.category,
    this.article,
    this.createdAt,
    this.knownCount = 0,
    this.unknownCount = 0,
    this.isFavorite = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'term': term,
      'definition': definition,
      'language': language.name, // Enum'ı yazı olarak kaydet (english/german)
      'category': category,
      'article': article,
      'createdAt': createdAt?.toIso8601String(),
      'knownCount': knownCount,
      'unknownCount': unknownCount,
      'isFavorite': isFavorite,
    };
  }

  factory Flashcard.fromMap(Map<dynamic, dynamic> map) {
    return Flashcard(
      id: map['id'] ?? '',
      term: map['term'] ?? '',
      definition: map['definition'] ?? '',
      // Yazıyı tekrar Enum'a çevir
      language: map['language'] == 'german'
          ? Language.german
          : Language.english,
      category: map['category'],
      article: map['article'],
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? ''),
      knownCount: _readCount(map['knownCount']),
      unknownCount: _readCount(map['unknownCount']),
      isFavorite: map['isFavorite'] == true,
    );
  }

  Flashcard copyWith({
    String? term,
    String? definition,
    String? article,
    int? knownCount,
    int? unknownCount,
    bool? isFavorite,
  }) {
    return Flashcard(
      id: id,
      term: term ?? this.term,
      definition: definition ?? this.definition,
      language: language,
      category: category,
      article: article ?? this.article,
      createdAt: createdAt,
      knownCount: knownCount ?? this.knownCount,
      unknownCount: unknownCount ?? this.unknownCount,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  static int _readCount(dynamic value) {
    if (value is int && value >= 0) return value;
    return int.tryParse(value?.toString() ?? '')?.clamp(0, 1 << 31).toInt() ??
        0;
  }
}
