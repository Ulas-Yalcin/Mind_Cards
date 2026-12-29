import 'package:file_picker/file_picker.dart';

Future<List<int>> readPlatformFile(PlatformFile file) async {
  throw FormatException('Dosya içeriği okunamadı: ${file.name}');
}
