import 'dart:convert';
import 'dart:typed_data';

import '../document_models.dart';
import '../text_decoding.dart';

final RegExp _lrcTimestampRegex = RegExp(r'\[\d{1,2}:\d{1,2}(?:\.\d{1,3})?\]');
final RegExp _lrcMetaRegex = RegExp(
  r'\[(?:ar|ti|al|by|au|re|ve|length|offset):[^\]]*\]',
  caseSensitive: false,
);

RawParseOutput parsePlainTextBytes(
  Uint8List bytes,
  String fallbackTitle, {
  required DocumentFormat format,
  String? extension,
}) {
  final raw = decodeBytesSmart(bytes);
  var text = raw;
  String? extractNote;

  if (format == DocumentFormat.json) {
    try {
      final decoded = jsonDecode(raw);
      text = const JsonEncoder.withIndent('  ').convert(decoded);
    } on FormatException {
      extractNote = 'Invalid JSON syntax; displaying raw file contents.';
      text = normalizeParagraphs(raw);
    }
  } else if (extension == 'lrc') {
    final cleanedLrc = raw
        .replaceAll(_lrcTimestampRegex, '')
        .replaceAll(_lrcMetaRegex, '');
    text = normalizeParagraphs(cleanedLrc);
  } else {
    text = normalizeParagraphs(raw);
  }

  final sections = text.isEmpty
      ? const <DocumentSection>[]
      : [DocumentSection(title: fallbackTitle, text: text)];

  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: fallbackTitle,
        format: format,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: text,
      wordCount: countWords(text),
      extractNote: extractNote ??
          (text.isEmpty ? 'This file appears to be empty.' : null),
    ),
  );
}
