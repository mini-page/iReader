import 'dart:typed_data';

enum DocumentFormat {
  pdf,
  epub,
  docx,
  odt,
  pptx,
  fb2,
  rtf,
  markdown,
  html,
  srt,
  plainText,
  json;

  bool get isReflowable => this != DocumentFormat.pdf;

  String get label => switch (this) {
        DocumentFormat.pdf => 'PDF',
        DocumentFormat.epub => 'EPUB',
        DocumentFormat.docx => 'DOCX',
        DocumentFormat.odt => 'ODT',
        DocumentFormat.pptx => 'PPTX',
        DocumentFormat.fb2 => 'FB2',
        DocumentFormat.rtf => 'RTF',
        DocumentFormat.markdown => 'Markdown',
        DocumentFormat.html => 'HTML',
        DocumentFormat.srt => 'SRT',
        DocumentFormat.plainText => 'Text',
        DocumentFormat.json => 'JSON',
      };

  static DocumentFormat fromName(String name) {
    for (final value in DocumentFormat.values) {
      if (value.name == name) return value;
    }
    return DocumentFormat.plainText;
  }
}

enum DocumentErrorReason {
  unsupported,
  encrypted,
  corrupted,
  archiveLimitExceeded,
  ioError,
}

class DocumentException implements Exception {
  final DocumentErrorReason reason;
  final String message;
  final Object? cause;

  const DocumentException({
    required this.reason,
    required this.message,
    this.cause,
  });

  const DocumentException.unsupported(this.message, {this.cause})
      : reason = DocumentErrorReason.unsupported;

  const DocumentException.encrypted(this.message, {this.cause})
      : reason = DocumentErrorReason.encrypted;

  const DocumentException.corrupted(this.message, {this.cause})
      : reason = DocumentErrorReason.corrupted;

  const DocumentException.archiveLimitExceeded(this.message, {this.cause})
      : reason = DocumentErrorReason.archiveLimitExceeded;

  const DocumentException.ioError(this.message, {this.cause})
      : reason = DocumentErrorReason.ioError;

  @override
  String toString() => 'DocumentException(${reason.name}): $message';
}

class DocumentSection {
  final String title;
  final String text;

  const DocumentSection({
    required this.title,
    required this.text,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'text': text,
      };

  factory DocumentSection.fromJson(Map<String, dynamic> json) {
    return DocumentSection(
      title: json['title'] as String? ?? '',
      text: json['text'] as String? ?? '',
    );
  }
}

class DocumentMetadata {
  final String title;
  final String? author;
  final String? coverPath;
  final DocumentFormat format;
  final int pageOrSectionCount;
  final bool isReflowable;

  const DocumentMetadata({
    required this.title,
    this.author,
    this.coverPath,
    required this.format,
    required this.pageOrSectionCount,
    required this.isReflowable,
  });

  DocumentMetadata copyWith({
    String? title,
    String? author,
    String? coverPath,
    DocumentFormat? format,
    int? pageOrSectionCount,
    bool? isReflowable,
  }) {
    return DocumentMetadata(
      title: title ?? this.title,
      author: author ?? this.author,
      coverPath: coverPath ?? this.coverPath,
      format: format ?? this.format,
      pageOrSectionCount: pageOrSectionCount ?? this.pageOrSectionCount,
      isReflowable: isReflowable ?? this.isReflowable,
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'author': author,
        'coverPath': coverPath,
        'format': format.name,
        'pageOrSectionCount': pageOrSectionCount,
        'isReflowable': isReflowable,
      };

  factory DocumentMetadata.fromJson(Map<String, dynamic> json) {
    final format = DocumentFormat.fromName(
      json['format'] as String? ?? DocumentFormat.plainText.name,
    );
    return DocumentMetadata(
      title: json['title'] as String? ?? 'Untitled',
      author: json['author'] as String?,
      coverPath: json['coverPath'] as String?,
      format: format,
      pageOrSectionCount: json['pageOrSectionCount'] as int? ?? 0,
      isReflowable: json['isReflowable'] as bool? ?? format.isReflowable,
    );
  }
}

class ParsedDocument {
  final DocumentMetadata metadata;
  final List<DocumentSection> sections;
  final String fullText;
  final int wordCount;
  final String? extractNote;

  const ParsedDocument({
    required this.metadata,
    required this.sections,
    required this.fullText,
    required this.wordCount,
    this.extractNote,
  });

  ParsedDocument copyWith({
    DocumentMetadata? metadata,
    List<DocumentSection>? sections,
    String? fullText,
    int? wordCount,
    String? extractNote,
  }) {
    return ParsedDocument(
      metadata: metadata ?? this.metadata,
      sections: sections ?? this.sections,
      fullText: fullText ?? this.fullText,
      wordCount: wordCount ?? this.wordCount,
      extractNote: extractNote ?? this.extractNote,
    );
  }

  Map<String, dynamic> toJson() => {
        'metadata': metadata.toJson(),
        'sections': sections.map((s) => s.toJson()).toList(growable: false),
        'fullText': fullText,
        'wordCount': wordCount,
        'extractNote': extractNote,
      };

  factory ParsedDocument.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'] as List<dynamic>? ?? const [];
    final sections = rawSections
        .whereType<Map<String, dynamic>>()
        .map(DocumentSection.fromJson)
        .toList(growable: false);
    final rawMeta = json['metadata'] as Map<String, dynamic>? ?? const {};
    final fullText = json['fullText'] as String? ?? '';
    return ParsedDocument(
      metadata: DocumentMetadata.fromJson(rawMeta),
      sections: sections,
      fullText: fullText,
      wordCount: json['wordCount'] as int? ?? countWords(fullText),
      extractNote: json['extractNote'] as String?,
    );
  }
}

/// Isolate-safe internal wrapper allowing parsers to return extracted cover
/// bytes alongside [ParsedDocument] without performing cache I/O in workers.
class RawParseOutput {
  final ParsedDocument document;
  final Uint8List? coverBytes;
  final String coverExt;

  const RawParseOutput({
    required this.document,
    this.coverBytes,
    this.coverExt = 'jpg',
  });
}

/// Fast whitespace-transition word counter that avoids allocating word lists.
int countWords(String text) {
  var count = 0;
  var inWord = false;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    final isWs = code <= 0x20 ||
        code == 0x00A0 ||
        code == 0x2000 ||
        code == 0x2001 ||
        code == 0x2002 ||
        code == 0x2003 ||
        code == 0x2009 ||
        code == 0x202F ||
        code == 0x205F ||
        code == 0x3000 ||
        code == 0xFEFF;
    if (!isWs && !inWord) {
      count++;
      inWord = true;
    } else if (isWs) {
      inWord = false;
    }
  }
  return count;
}

String fileNameFromPath(String filePath) {
  final slash = filePath.lastIndexOf('/');
  final backslash = filePath.lastIndexOf('\\');
  final sep = slash > backslash ? slash : backslash;
  return sep >= 0 ? filePath.substring(sep + 1) : filePath;
}

String fallbackTitleFromName(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.fb2.zip')) {
    return fileName.substring(0, fileName.length - '.fb2.zip'.length);
  }
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

String extensionFromName(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.fb2.zip')) return 'fb2.zip';
  final dot = lower.lastIndexOf('.');
  if (dot <= 0 || dot == lower.length - 1) return '';
  return lower.substring(dot + 1);
}

String joinSectionsText(List<DocumentSection> sections) {
  final parts = <String>[];
  for (final section in sections) {
    final body = section.text.trim();
    final title = section.title.trim();
    if (body.isEmpty) continue;
    if (title.isEmpty ||
        body.startsWith(title) ||
        RegExp(r'^(Chapter|Section|Slide)\s+\d+$').hasMatch(title)) {
      parts.add(body);
    } else {
      parts.add('$title\n\n$body');
    }
  }
  return parts.join('\n\n');
}
