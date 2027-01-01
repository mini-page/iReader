import 'dart:typed_data';

import '../document_models.dart';
import '../text_decoding.dart';

RawParseOutput parseHtmlBytes(Uint8List bytes, String fallbackTitle) {
  final raw = decodeBytesSmart(bytes);
  final extracted = extractHtmlDocumentText(raw, stripNav: true);
  final title = extracted.title ?? fallbackTitle;
  final text = extracted.text;
  final sections = text.isEmpty
      ? const <DocumentSection>[]
      : [DocumentSection(title: title, text: text)];

  return RawParseOutput(
    document: ParsedDocument(
      metadata: DocumentMetadata(
        title: title,
        format: DocumentFormat.html,
        pageOrSectionCount: sections.length,
        isReflowable: true,
      ),
      sections: sections,
      fullText: text,
      wordCount: countWords(text),
      extractNote:
          text.isEmpty ? 'No readable text was found in this HTML file.' : null,
    ),
  );
}
