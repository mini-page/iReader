import 'dart:io';
import 'package:path_provider/path_provider.dart';

class DocumentStorageService {
  static const String folderName = 'iReader_Saved_Documents';

  static Future<Directory> getStorageDirectory() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${baseDir.path}/$folderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> saveAsTxt(String title, String content) async {
    final dir = await getStorageDirectory();
    // Sanitize title for filename
    final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final fileName = safeTitle.isEmpty ? 'Document_${DateTime.now().millisecondsSinceEpoch}.txt' : '$safeTitle.txt';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(content);
    return file;
  }

  static Future<List<File>> listSavedDocuments() async {
    final dir = await getStorageDirectory();
    final files = dir.listSync().whereType<File>().toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }
}
