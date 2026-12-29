import 'package:file_picker/file_picker.dart';

import '../providers/game_provider.dart';
import 'file_bytes.dart';
import 'file_service.dart';

class BackupService {
  static Future<String?> saveBackup(
    GameProvider provider, {
    List<String>? cardIds,
  }) {
    final selectionName = cardIds == null ? 'tum-kartlar' : 'secili-kartlar';
    return FilePicker.platform.saveFile(
      dialogTitle: 'Yedeği kaydet',
      fileName: 'mind-cards-$selectionName.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      bytes: provider.createBackup(cardIds: cardIds),
    );
  }

  static Future<int?> pickAndRestore(GameProvider provider) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    if (file.size > FileService.maxFileSizeBytes) {
      throw const FormatException('Yedek dosyası 20 MB sınırını aşıyor.');
    }
    final bytes = file.bytes ?? await readPlatformFile(file);
    return provider.restoreBackup(bytes);
  }
}
