import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

import '../models/flashcard_model.dart';

class ImportIssue {
  const ImportIssue({required this.lineNumber, required this.message});

  final int lineNumber;
  final String message;
}

class ImportPreview {
  const ImportPreview({
    required this.fileName,
    required this.cards,
    required this.duplicates,
    required this.issues,
    required this.totalLines,
  });

  final String fileName;
  final List<Flashcard> cards;
  final List<Flashcard> duplicates;
  final List<ImportIssue> issues;
  final int totalLines;
}

class FileService {
  static const int maxFileSizeBytes = 20 * 1024 * 1024;

  static String extractText(String extension, List<int> bytes) {
    switch (extension.toLowerCase()) {
      case 'txt':
        return utf8.decode(bytes);
      case 'pdf':
        return _extractPdfText(bytes);
      case 'docx':
        return _extractDocxText(bytes);
      default:
        throw FormatException('Desteklenmeyen dosya türü: .$extension');
    }
  }

  static ImportPreview previewText({
    required String fileName,
    required String text,
    required Language language,
    required String? category,
    required bool Function(String term) isDuplicate,
    required String Function() createId,
  }) {
    if (text.trim().isEmpty) {
      throw const FormatException(
        'Dosyada okunabilir metin bulunamadı. Taranmış PDF dosyaları OCR gerektirir.',
      );
    }

    final cards = <Flashcard>[];
    final duplicates = <Flashcard>[];
    final issues = <ImportIssue>[];
    final lines = const LineSplitter().convert(text);
    final termsInFile = <String>{};

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index].trim();
      if (line.isEmpty) continue;

      final separator = line.indexOf('=');
      if (separator < 0) {
        issues.add(
          ImportIssue(
            lineNumber: index + 1,
            message: 'Kelime=anlam biçiminde ayraç bulunamadı.',
          ),
        );
        continue;
      }

      final term = line.substring(0, separator).trim();
      final definition = line.substring(separator + 1).trim();
      if (term.isEmpty || definition.isEmpty) {
        issues.add(
          ImportIssue(
            lineNumber: index + 1,
            message: 'Kelime veya anlam alanı boş.',
          ),
        );
        continue;
      }
      if (term.length > 200 || definition.length > 2000) {
        issues.add(
          ImportIssue(
            lineNumber: index + 1,
            message: 'Satır beklenenden uzun olduğu için atlandı.',
          ),
        );
        continue;
      }

      final article = language == Language.german
          ? _articleFromTerm(term)
          : null;
      final card = Flashcard(
        id: createId(),
        term: term,
        definition: definition,
        language: language,
        category: category,
        article: article,
        createdAt: DateTime.now(),
      );
      final normalizedTerm = term.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (isDuplicate(term) || !termsInFile.add(normalizedTerm)) {
        duplicates.add(card);
      } else {
        cards.add(card);
      }
    }

    return ImportPreview(
      fileName: fileName,
      cards: cards,
      duplicates: duplicates,
      issues: issues,
      totalLines: lines.length,
    );
  }

  static String _extractPdfText(List<int> bytes) {
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      if (text.trim().isEmpty) {
        throw const FormatException(
          'PDF içinde çıkarılabilir metin bulunamadı. Taranmış PDF dosyaları OCR gerektirir.',
        );
      }
      return text;
    } on FormatException {
      rethrow;
    } catch (error) {
      throw FormatException('PDF okunamadı: $error');
    } finally {
      document?.dispose();
    }
  }

  static String _extractDocxText(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final contentFile = archive.findFile('word/document.xml');
      if (contentFile == null) {
        throw const FormatException('DOCX içinde belge metni bulunamadı.');
      }

      final xml = utf8.decode(contentFile.content);
      final document = XmlDocument.parse(xml);
      final paragraphs = document
          .findAllElements('w:p')
          .map(
            (paragraph) => paragraph
                .findAllElements('w:t')
                .map((node) => node.innerText)
                .join(),
          );
      final text = paragraphs
          .where((line) => line.trim().isNotEmpty)
          .join('\n');
      if (text.isEmpty) {
        throw const FormatException(
          'DOCX içinde içe aktarılabilir metin bulunamadı.',
        );
      }
      return text;
    } on FormatException {
      rethrow;
    } catch (error) {
      throw FormatException('DOCX okunamadı: $error');
    }
  }

  static String? _articleFromTerm(String term) {
    final firstWord = term.trim().split(RegExp(r'\s+')).first.toLowerCase();
    return const {'der', 'die', 'das'}.contains(firstWord) ? firstWord : null;
  }
}
