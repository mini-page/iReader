import 'dart:typed_data';

import '../document_models.dart';
import '../text_decoding.dart';

final RegExp _cueIndexRegex = RegExp(r'^\d+$');
final RegExp _timestampRegex = RegExp(
  r'^\d{1,2}:\d{2}:\d{2}[,\.]\d{3}\s*-->\s*\d{1,2}:\d{2}:\d{2}[,\.]\d{3}',
);
final RegExp _htmlTagRegex = RegExp(r'<[^>]+>');
final RegExp _assTagRegex = RegExp(r'\{\\[^}]*\}');

RawParseOutput parseSrtBytes(Uint8List bytes, String fallbackTitle) {
  final raw = decodeBytesSmart(bytes);
  final text = extractSrtText(raw);
  final sections = text.isEmpty
      ? const <DocumentSection>[]
      : [DocumentSection(title: fallbackTitle, text: text)];

  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: fallbackTitle,
        format: DocumentFormat.srt,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: text,
      wordCount: countWords(text),
      extractNote:
          text.isEmpty ? 'No readable subtitles were found in this SRT file.' : null,
    ),
  );
}

String extractSrtText(String raw) {
  final unified = raw
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceFirst('\uFEFF', '');

  final blocks = unified.split(RegExp(r'\n{2,}'));
  final cues = <String>[];

  for (final block in blocks) {
    final lines = block.split('\n');
    final keptLines = <String>[];
    var seenTimestamp = false;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.toUpperCase() == 'WEBVTT') continue;
      if (_timestampRegex.hasMatch(line)) {
        seenTimestamp = true;
        continue;
      }
      if (!seenTimestamp && keptLines.isEmpty && _cueIndexRegex.hasMatch(line)) {
        continue;
      }

      final stripped = decodeHtmlEntities(
        line.replaceAll(_assTagRegex, '').replaceAll(_htmlTagRegex, ''),
      );
      final cleaned = cleanWhitespace(stripped);
      if (cleaned.isNotEmpty) {
        keptLines.add(cleaned);
      }
    }

    if (keptLines.isNotEmpty) {
      cues.add(keptLines.join(' '));
    }
  }

  return cues.join('\n\n');
}
