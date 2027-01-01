import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../features/reader/domain/reader_engine.dart' show sanitizeText;
import '../document_models.dart';
import '../pdf_layout_reflow.dart';

RawParseOutput parsePdfBytes(Uint8List bytes, String fallbackTitle) {
  final PdfDocument document;
  try {
    document = PdfDocument(inputBytes: bytes);
  } catch (e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('password') ||
        msg.contains('encrypt') ||
        msg.contains('security')) {
      throw const DocumentException.encrypted(
        'This PDF is password-protected or encrypted and cannot be opened.',
      );
    }
    throw DocumentException.corrupted(
      'Unable to parse PDF file.',
      cause: e,
    );
  }

  try {
    final pageCount = document.pages.count;
    final infoTitle = document.documentInformation.title.trim();
    final infoAuthor = document.documentInformation.author.trim();
    final title = infoTitle.isNotEmpty ? infoTitle : fallbackTitle;
    final author = infoAuthor.isNotEmpty ? infoAuthor : null;

    final extractor = PdfTextExtractor(document);
    final pages = <PdfPageLines>[];

    for (var i = 0; i < pageCount; i++) {
      final page = document.pages[i];
      final size = page.size;
      final extractedLines = extractor.extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      );

      final records = <PdfLineRecord>[];
      for (final line in extractedLines) {
        final txt = line.text;
        if (txt.trim().isEmpty) continue;
        records.add(PdfLineRecord(
          text: txt,
          left: line.bounds.left,
          top: line.bounds.top,
          right: line.bounds.right,
          bottom: line.bounds.bottom,
          fontSize: line.fontSize,
        ));
      }

      pages.add(PdfPageLines(
        pageIndex: i,
        pageWidth: size.width,
        pageHeight: size.height,
        lines: records,
      ));
    }

    final reflowed = reflowPdfPages(pages);
    final cleaned = sanitizeText(reflowed);
    final wordCount = countWords(cleaned);

    final String? extractNote;
    final List<DocumentSection> sections;
    if (cleaned.isEmpty && pageCount > 0) {
      extractNote =
          'This PDF appears to be scanned or image-based with no selectable text.';
      sections = const [];
    } else if (cleaned.isEmpty) {
      extractNote = 'No readable text was found in this PDF.';
      sections = const [];
    } else {
      extractNote = null;
      sections = [DocumentSection(title: title, text: cleaned)];
    }

    return RawParseOutput(
      document: ParsedDocument(
        metadata: DocumentMetadata(
          title: title,
          author: author,
          format: DocumentFormat.pdf,
          pageOrSectionCount: pageCount,
          isReflowable: false,
        ),
        sections: sections,
        fullText: cleaned,
        wordCount: wordCount,
        extractNote: extractNote,
      ),
    );
  } on DocumentException {
    rethrow;
  } catch (e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('password') || msg.contains('encrypt')) {
      throw const DocumentException.encrypted(
        'This PDF is password-protected or encrypted.',
      );
    }
    throw DocumentException.corrupted(
      'Failed to extract text from PDF.',
      cause: e,
    );
  } finally {
    document.dispose();
  }
}
