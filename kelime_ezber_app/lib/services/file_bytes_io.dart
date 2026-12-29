import 'dart:io';

import 'package:file_picker/file_picker.dart';

Future<List<int>> readPlatformFile(PlatformFile file) async {
  final path = file.path;
  if (path == null) {
    throw FormatException('Dosya içeriği okunamadı: ${file.name}');
  }
  return File(path).readAsBytes();
}
