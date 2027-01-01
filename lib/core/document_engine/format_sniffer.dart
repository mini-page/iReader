import 'dart:io';
import 'dart:typed_data';

import 'document_models.dart';
import 'safe_zip_reader.dart';
import 'text_decoding.dart';

/// Detects document format via magic bytes, ZIP container entries, and head
/// text inspection, falling back to file extension when unambiguous.
class FormatSniffer {
  FormatSniffer._();

  static const int _headSampleSize = 4096;

  static const List<int> _ole2Magic = [
    0xD0,
    0xCF,
    0x11,
    0xE0,
    0xA1,
    0xB1,
    0x1A,
    0xE1,
  ];

  static final RegExp _srtCueRegex = RegExp(
    r'(?:^\d+\r?\n)?\d{1,2}:\d{2}:\d{2}[,\.]\d{3}\s*-->\s*'
    r'\d{1,2}:\d{2}:\d{2}[,\.]\d{3}',
    multiLine: true,
  );

  static final RegExp _htmlBlockTagRegex = RegExp(
    r'<(?:html|head|body|article|main|section|div|p|h[1-6]|table|ul|ol)\b',
    caseSensitive: false,
  );

  static final RegExp _htmlCloseTagRegex = RegExp(
    r'</(?:html|head|body|article|main|section|div|p|h[1-6]|table|ul|ol)>',
    caseSensitive: false,
  );

  static DocumentFormat sniffFile(String filePath, {String? fileName}) {
    final effectiveName = fileName ?? fileNameFromPath(filePath);
    final ext = extensionFromName(effectiveName);

    final file = File(filePath);
    if (!file.existsSync()) {
      throw DocumentException.ioError('File not found: $filePath');
    }

    final Uint8List head;
    try {
      final raf = file.openSync(mode: FileMode.read);
      try {
        final len = raf.lengthSync();
        final toRead = len < _headSampleSize ? len : _headSampleSize;
        head = toRead > 0 ? raf.readSync(toRead) : Uint8List(0);
      } finally {
        raf.closeSync();
      }
    } catch (e) {
      throw DocumentException.ioError('Unable to read file header.', cause: e);
    }

    final binaryHit = _checkBinarySignatures(head, ext);
    if (binaryHit != null) return binaryHit;

    if (_isZipMagic(head)) {
      final reader = SafeZipReader.openFile(filePath);
      try {
        return _sniffZipContainer(reader, ext);
      } finally {
        reader.close();
      }
    }

    return _sniffTextOrExtension(head, ext);
  }

  static DocumentFormat sniffBytes(Uint8List bytes, {String? fileName}) {
    final ext = fileName != null ? extensionFromName(fileName) : '';
    final headLen = bytes.length < _headSampleSize ? bytes.length : _headSampleSize;
    final head = Uint8List.sublistView(bytes, 0, headLen);

    final binaryHit = _checkBinarySignatures(head, ext);
    if (binaryHit != null) return binaryHit;

    if (_isZipMagic(head)) {
      final reader = SafeZipReader.fromBytes(bytes);
      try {
        return _sniffZipContainer(reader, ext);
      } finally {
        reader.close();
      }
    }

    return _sniffTextOrExtension(head, ext);
  }

  static DocumentFormat? _checkBinarySignatures(Uint8List head, String ext) {
    if (_hasPdfMagic(head)) {
      return DocumentFormat.pdf;
    }

    if (_startsWithBytes(head, _ole2Magic)) {
      final hint = switch (ext) {
        'doc' =>
          'Legacy Word binary format (.doc) is not supported. '
              'Please save or convert it to .docx or PDF.',
        'ppt' =>
          'Legacy PowerPoint binary format (.ppt) is not supported. '
              'Please save or convert it to .pptx or PDF.',
        'xls' => 'Excel spreadsheets (.xls) are not supported in iReader.',
        _ =>
          'Legacy or encrypted Office binary container (OLE2) is not supported. '
              'Please convert to .docx, .pptx, or PDF.',
      };
      throw DocumentException.unsupported(hint);
    }

    if (_isPalmDbEbook(head)) {
      throw const DocumentException.unsupported(
        'Kindle/PalmDB eBook format (MOBI/AZW/PRC) is not supported. '
        'Please convert it to EPUB (for example using Calibre) and reopen.',
      );
    }

    return null;
  }

  static bool _hasPdfMagic(Uint8List head) {
    // Allow leading BOM or whitespace up to 1024 bytes per PDF specification.
    final limit = head.length < 1024 ? head.length - 5 : 1019;
    for (var i = 0; i <= limit; i++) {
      if (head[i] == 0x25 && // %
          head[i + 1] == 0x50 && // P
          head[i + 2] == 0x44 && // D
          head[i + 3] == 0x46 && // F
          head[i + 4] == 0x2D) {
        return true;
      }
    }
    return false;
  }

  static bool _isZipMagic(Uint8List head) {
    if (head.length < 4) return false;
    if (head[0] != 0x50 || head[1] != 0x4B) return false; // PK
    return (head[2] == 0x03 && head[3] == 0x04) ||
        (head[2] == 0x05 && head[3] == 0x06) ||
        (head[2] == 0x07 && head[3] == 0x08);
  }

  static bool _startsWithBytes(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static bool _isPalmDbEbook(Uint8List head) {
    if (head.length < 68) return false;
    final tag = String.fromCharCodes(head.sublist(60, 68));
    return tag == 'BOOKMOBI' || tag == 'TEXtREAd' || tag == 'PNRdPPrs';
  }

  static DocumentFormat _sniffZipContainer(SafeZipReader reader, String ext) {
    if (reader.containsEntry('mimetype')) {
      final mime = (reader.readText('mimetype') ?? '').trim().toLowerCase();
      if (mime.contains('application/epub+zip')) {
        return DocumentFormat.epub;
      }
      if (mime.contains('application/vnd.oasis.opendocument.text')) {
        return DocumentFormat.odt;
      }
    }

    final names = reader.entryNames;
    if (reader.containsEntry('meta-inf/container.xml') ||
        names.any((k) => k.endsWith('.opf'))) {
      return DocumentFormat.epub;
    }
    if (reader.containsEntry('word/document.xml')) {
      return DocumentFormat.docx;
    }
    if (reader.containsEntry('ppt/presentation.xml') ||
        names.any((k) => k.startsWith('ppt/slides/slide'))) {
      return DocumentFormat.pptx;
    }
    if (reader.containsEntry('content.xml') &&
        (reader.containsEntry('meta.xml') || ext == 'odt')) {
      return DocumentFormat.odt;
    }
    if (ext == 'fb2.zip' || names.any((k) => k.endsWith('.fb2'))) {
      return DocumentFormat.fb2;
    }

    return switch (ext) {
      'epub' => DocumentFormat.epub,
      'odt' => DocumentFormat.odt,
      'docx' => DocumentFormat.docx,
      'pptx' => DocumentFormat.pptx,
      'fb2' || 'fb2.zip' => DocumentFormat.fb2,
      _ => throw const DocumentException.unsupported(
          'Unsupported ZIP-based archive format.',
        ),
    };
  }

  static DocumentFormat _sniffTextOrExtension(Uint8List head, String ext) {
    final text = decodeBytesSmart(head).trimLeft();
    final lower = text.toLowerCase();

    if (lower.startsWith('{\\rtf')) {
      return DocumentFormat.rtf;
    }

    if (lower.contains('<fictionbook')) {
      return DocumentFormat.fb2;
    }

    if (lower.startsWith('<!doctype html') ||
        lower.startsWith('<html') ||
        (lower.startsWith('<!--') && lower.contains('<html'))) {
      return DocumentFormat.html;
    }

    if (_srtCueRegex.hasMatch(text) &&
        (ext == 'srt' || ext == 'vtt' || ext.isEmpty || ext == 'txt')) {
      return DocumentFormat.srt;
    }

    // Require clear HTML structure when extension is not already html/htm.
    if (ext != 'md' && ext != 'markdown' && ext != 'json' && ext != 'srt') {
      final openMatches = _htmlBlockTagRegex.allMatches(text).length;
      final closeMatches = _htmlCloseTagRegex.allMatches(text).length;
      if (openMatches >= 2 && closeMatches >= 1) {
        return DocumentFormat.html;
      }
    }

    return switch (ext) {
      'pdf' => DocumentFormat.pdf,
      'epub' => DocumentFormat.epub,
      'docx' => DocumentFormat.docx,
      'odt' => DocumentFormat.odt,
      'pptx' => DocumentFormat.pptx,
      'fb2' || 'fb2.zip' => DocumentFormat.fb2,
      'rtf' => DocumentFormat.rtf,
      'md' || 'markdown' => DocumentFormat.markdown,
      'html' || 'htm' => DocumentFormat.html,
      'srt' => DocumentFormat.srt,
      'json' => DocumentFormat.json,
      'txt' || 'lrc' || 'csv' || 'log' => DocumentFormat.plainText,
      'doc' => throw const DocumentException.unsupported(
          'Legacy Word binary format (.doc) is not supported. '
          'Please convert to .docx or PDF.',
        ),
      'ppt' => throw const DocumentException.unsupported(
          'Legacy PowerPoint binary format (.ppt) is not supported. '
          'Please convert to .pptx or PDF.',
        ),
      'mobi' || 'azw' || 'azw3' || 'prc' => throw const DocumentException.unsupported(
          'Kindle eBook format is not supported. Please convert it to EPUB '
          'and reopen.',
        ),
      '' => text.isNotEmpty
          ? DocumentFormat.plainText
          : throw const DocumentException.unsupported(
              'Unsupported or empty file.',
            ),
      _ => throw DocumentException.unsupported(
          'Unsupported file format: .$ext',
        ),
    };
  }
}
