import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:red_reader/core/document_engine/document_engine.dart';
import 'package:red_reader/core/document_engine/parsers/docx_parser.dart';
import 'package:red_reader/core/document_engine/parsers/epub_parser.dart';
import 'package:red_reader/core/document_engine/parsers/fb2_parser.dart';
import 'package:red_reader/core/document_engine/parsers/html_parser.dart';
import 'package:red_reader/core/document_engine/parsers/markdown_parser.dart';
import 'package:red_reader/core/document_engine/parsers/odt_parser.dart';
import 'package:red_reader/core/document_engine/parsers/plain_text_parser.dart';
import 'package:red_reader/core/document_engine/parsers/pptx_parser.dart';
import 'package:red_reader/core/document_engine/parsers/rtf_parser.dart';
import 'package:red_reader/core/document_engine/parsers/srt_parser.dart';
import 'package:red_reader/core/document_engine/text_decoding.dart';

Uint8List _buildZip(Map<String, List<int>> files, {bool deflate = true}) {
  final archive = Archive();
  for (final entry in files.entries) {
    final data = entry.value;
    if (deflate) {
      archive.addFile(ArchiveFile(entry.key, data.length, data));
    } else {
      archive.addFile(ArchiveFile.noCompress(entry.key, data.length, data));
    }
  }
  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded ?? const []);
}

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

Uint8List _buildPalmDb(String tag) {
  final bytes = Uint8List(80);
  final tagBytes = ascii.encode(tag);
  bytes.setRange(60, 60 + tagBytes.length, tagBytes);
  return bytes;
}

void main() {
  group('FormatSniffer', () {
    test('detects PDF magic bytes regardless of extension', () {
      final bytes = _utf8('%PDF-1.7\n1 0 obj\n');
      expect(FormatSniffer.sniffBytes(bytes, fileName: 'renamed.bin'),
          DocumentFormat.pdf);
    });

    test('rejects OLE2 legacy .doc and .ppt with helpful unsupported error', () {
      final ole2 = Uint8List.fromList(
        [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0, 0, 0],
      );
      expect(
        () => FormatSniffer.sniffBytes(ole2, fileName: 'legacy.doc'),
        throwsA(isA<DocumentException>()
            .having((e) => e.reason, 'reason', DocumentErrorReason.unsupported)
            .having((e) => e.message, 'message', contains('.docx'))),
      );
      expect(
        () => FormatSniffer.sniffBytes(ole2, fileName: 'deck.ppt'),
        throwsA(isA<DocumentException>()
            .having((e) => e.reason, 'reason', DocumentErrorReason.unsupported)
            .having((e) => e.message, 'message', contains('.pptx'))),
      );
    });

    test('rejects PalmDB BOOKMOBI and TEXtREAd advising EPUB conversion', () {
      for (final tag in ['BOOKMOBI', 'TEXtREAd']) {
        expect(
          () => FormatSniffer.sniffBytes(_buildPalmDb(tag), fileName: 'b.mobi'),
          throwsA(isA<DocumentException>()
              .having(
                  (e) => e.reason, 'reason', DocumentErrorReason.unsupported)
              .having((e) => e.message, 'message', contains('EPUB'))),
        );
      }
    });

    test('detects RTF, FB2, HTML, and SRT by head content', () {
      expect(
        FormatSniffer.sniffBytes(_utf8(r'{\rtf1\ansi Hello world}')),
        DocumentFormat.rtf,
      );
      expect(
        FormatSniffer.sniffBytes(
          _utf8('<?xml version="1.0"?><FictionBook><body></body></FictionBook>'),
        ),
        DocumentFormat.fb2,
      );
      expect(
        FormatSniffer.sniffBytes(_utf8('<!DOCTYPE html><html><body>Hi</body></html>')),
        DocumentFormat.html,
      );
      expect(
        FormatSniffer.sniffBytes(
          _utf8('1\n00:00:01,000 --> 00:00:04,000\nHello there.\n'),
          fileName: 'subs.srt',
        ),
        DocumentFormat.srt,
      );
    });

    test('detects EPUB, ODT, DOCX, PPTX, and FB2.ZIP containers', () {
      final epub = _buildZip({
        'mimetype': _utf8('application/epub+zip'),
        'META-INF/container.xml': _utf8('<container/>'),
      });
      final odt = _buildZip({
        'mimetype': _utf8('application/vnd.oasis.opendocument.text'),
        'content.xml': _utf8('<office:document-content/>'),
      });
      final docx = _buildZip({
        'word/document.xml': _utf8('<w:document/>'),
      });
      final pptx = _buildZip({
        'ppt/presentation.xml': _utf8('<p:presentation/>'),
        'ppt/slides/slide1.xml': _utf8('<p:sld/>'),
      });
      final fb2Zip = _buildZip({
        'novel.fb2': _utf8('<FictionBook/>'),
      });

      expect(FormatSniffer.sniffBytes(epub), DocumentFormat.epub);
      expect(FormatSniffer.sniffBytes(odt), DocumentFormat.odt);
      expect(FormatSniffer.sniffBytes(docx), DocumentFormat.docx);
      expect(FormatSniffer.sniffBytes(pptx), DocumentFormat.pptx);
      expect(FormatSniffer.sniffBytes(fb2Zip, fileName: 'novel.fb2.zip'),
          DocumentFormat.fb2);
    });
  });

  group('Text decoding', () {
    test('decodes UTF-16 LE/BE BOM, UTF-8 BOM, and Latin-1 fallback', () {
      final utf16Le = Uint8List.fromList([0xFF, 0xFE, 0x48, 0x00, 0x69, 0x00]);
      final utf16Be = Uint8List.fromList([0xFE, 0xFF, 0x00, 0x48, 0x00, 0x69]);
      final utf8Bom = Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x48, 0x69]);
      final invalidUtf8 = Uint8List.fromList([0x63, 0x61, 0x66, 0xE9]); // café

      expect(decodeBytesSmart(utf16Le), 'Hi');
      expect(decodeBytesSmart(utf16Be), 'Hi');
      expect(decodeBytesSmart(utf8Bom), 'Hi');
      expect(decodeBytesSmart(invalidUtf8), 'café');
    });
  });

  group('SafeZipReader security guards', () {
    test('rejects path traversal entries', () {
      expect(SafeZipReader.normalizeEntryPath('../etc/passwd'), isNull);
      expect(SafeZipReader.normalizeEntryPath('OEBPS/../../secret'), isNull);
      expect(SafeZipReader.normalizeEntryPath('/abs/path.xml'), isNull);
      expect(SafeZipReader.normalizeEntryPath('C:\\win\\file.xml'), isNull);
      expect(
        SafeZipReader.normalizeEntryPath('OEBPS/Text/Ch1.xhtml'),
        'oebps/text/ch1.xhtml',
      );
      expect(
        SafeZipReader.resolveRelativePath('oebps/toc.ncx', '../Text/ch1.xhtml#p2'),
        'text/ch1.xhtml',
      );
      expect(
        SafeZipReader.resolveRelativePath('toc.ncx', '../../escape.xml'),
        isNull,
      );

      final malicious = _buildZip({'../evil.txt': _utf8('boom')});
      expect(
        () => SafeZipReader.fromBytes(malicious),
        throwsA(isA<DocumentException>()
            .having((e) => e.reason, 'reason', DocumentErrorReason.corrupted)),
      );
    });

    test('enforces entry count, single entry size, and compression ratio limits',
        () {
      final many = _buildZip({
        'a.txt': _utf8('1'),
        'b.txt': _utf8('2'),
        'c.txt': _utf8('3'),
      });
      expect(
        () => SafeZipReader.fromBytes(many, maxEntries: 2),
        throwsA(isA<DocumentException>().having(
          (e) => e.reason,
          'reason',
          DocumentErrorReason.archiveLimitExceeded,
        )),
      );

      final bombPayload = Uint8List(2 * 1024 * 1024); // 2 MB of zeroes
      final bombZip = _buildZip({'bomb.txt': bombPayload}, deflate: true);
      expect(
        () => SafeZipReader.fromBytes(bombZip),
        throwsA(isA<DocumentException>().having(
          (e) => e.reason,
          'reason',
          DocumentErrorReason.archiveLimitExceeded,
        )),
      );

      final largeEntry = _buildZip({'big.txt': Uint8List(1024)});
      expect(
        () => SafeZipReader.fromBytes(largeEntry, maxEntryBytes: 512),
        throwsA(isA<DocumentException>().having(
          (e) => e.reason,
          'reason',
          DocumentErrorReason.archiveLimitExceeded,
        )),
      );
    });
  });

  group('Format parsers', () {
    test('parses EPUB3 nav, EPUB2 ncx fallback, metadata, and cover bytes', () {
      final epubBytes = _buildZip({
        'mimetype': _utf8('application/epub+zip'),
        'META-INF/container.xml': _utf8('''
          <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
            <rootfiles>
              <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
            </rootfiles>
          </container>
        '''),
        'OEBPS/content.opf': _utf8('''
          <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
            <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
              <dc:title>Deep Focus</dc:title>
              <dc:creator>Ada Lovelace</dc:creator>
            </metadata>
            <manifest>
              <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
              <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
              <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
              <item id="ch2" href="ch2.xhtml" media-type="application/xhtml+xml"/>
              <item id="cov" href="cover.png" media-type="image/png" properties="cover-image"/>
            </manifest>
            <spine>
              <itemref idref="ch1"/>
              <itemref idref="ch2"/>
            </spine>
          </package>
        '''),
        'OEBPS/nav.xhtml': _utf8('''
          <html><body><nav epub:type="toc"><ol>
            <li><a href="ch1.xhtml">Opening</a></li>
          </ol></nav></body></html>
        '''),
        'OEBPS/toc.ncx': _utf8('''
          <ncx><navMap>
            <navPoint id="n1"><navLabel><text>Old Title</text></navLabel><content src="ch1.xhtml"/></navPoint>
            <navPoint id="n2"><navLabel><text>Closing</text></navLabel><content src="ch2.xhtml"/></navPoint>
          </navMap></ncx>
        '''),
        'OEBPS/ch1.xhtml': _utf8('<html><body><p>First chapter text.</p></body></html>'),
        'OEBPS/ch2.xhtml': _utf8('<html><body><p>Second chapter text.</p></body></html>'),
        'OEBPS/cover.png': Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]),
      });

      final output = parseEpubBytes(epubBytes, 'Fallback');
      expect(output.document.metadata.title, 'Deep Focus');
      expect(output.document.metadata.author, 'Ada Lovelace');
      expect(output.document.sections.length, 2);
      expect(output.document.sections[0].title, 'Opening');
      expect(output.document.sections[1].title, 'Closing');
      expect(output.coverExt, 'png');
      expect(output.coverBytes, isNotEmpty);
    });

    test('parses DOCX paragraphs, headings, numbering, and metadata', () {
      final docxBytes = _buildZip({
        'docProps/core.xml': _utf8('''
          <cp:coreProperties xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties">
            <dc:title>Design Spec</dc:title>
            <dc:creator>Grace Hopper</dc:creator>
          </cp:coreProperties>
        '''),
        'word/document.xml': _utf8('''
          <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
            <w:body>
              <w:p>
                <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
                <w:r><w:t>Overview</w:t></w:r>
              </w:p>
              <w:p><w:r><w:t>Intro paragraph.</w:t></w:r></w:p>
              <w:p>
                <w:pPr><w:numPr><w:numId w:val="1"/></w:numPr></w:pPr>
                <w:r><w:t>Item one</w:t></w:r>
              </w:p>
              <w:p>
                <w:pPr><w:numPr><w:numId w:val="1"/></w:numPr></w:pPr>
                <w:r><w:t>Item two</w:t></w:r>
              </w:p>
            </w:body>
          </w:document>
        '''),
      });

      final doc = parseDocxBytes(docxBytes, 'Fallback').document;
      expect(doc.metadata.title, 'Design Spec');
      expect(doc.metadata.author, 'Grace Hopper');
      expect(doc.sections.single.title, 'Overview');
      expect(doc.fullText, contains('Intro paragraph.'));
      expect(doc.fullText, contains('1. Item one'));
      expect(doc.fullText, contains('2. Item two'));
    });

    test('parses ODT headings, paragraphs, spaces, tabs, and line breaks', () {
      final odtBytes = _buildZip({
        'mimetype': _utf8('application/vnd.oasis.opendocument.text'),
        'meta.xml': _utf8('''
          <office:document-meta xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
                                xmlns:dc="http://purl.org/dc/elements/1.1/">
            <office:meta>
              <dc:title>Open Notes</dc:title>
              <dc:creator>Alan Turing</dc:creator>
            </office:meta>
          </office:document-meta>
        '''),
        'content.xml': _utf8('''
          <office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
                                   xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">
            <office:body><office:text>
              <text:h text:outline-level="1">Chapter One</text:h>
              <text:p>Hello<text:s text:c="2"/>world<text:line-break/>Next<text:tab/>line.</text:p>
            </office:text></office:body>
          </office:document-content>
        '''),
      });

      final doc = parseOdtBytes(odtBytes, 'Fallback').document;
      expect(doc.metadata.title, 'Open Notes');
      expect(doc.metadata.author, 'Alan Turing');
      expect(doc.sections.single.title, 'Chapter One');
      expect(doc.sections.single.text, 'Hello world\nNext line.');
    });

    test('parses PPTX slides sorted numerically with speaker notes', () {
      final pptxBytes = _buildZip({
        'ppt/presentation.xml': _utf8('<p:presentation/>'),
        'ppt/slides/slide10.xml': _utf8('''
          <p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
                 xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
            <p:cSld><p:spTree>
              <p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                <p:txBody><a:p><a:r><a:t>Tenth</a:t></a:r></a:p></p:txBody></p:sp>
              <p:sp><p:txBody><a:p><a:r><a:t>End slide</a:t></a:r></a:p></p:txBody></p:sp>
            </p:spTree></p:cSld>
          </p:sld>
        '''),
        'ppt/slides/slide2.xml': _utf8('''
          <p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
                 xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
            <p:cSld><p:spTree>
              <p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                <p:txBody><a:p><a:r><a:t>Second</a:t></a:r></a:p></p:txBody></p:sp>
              <p:sp><p:txBody><a:p><a:r><a:t>Body text</a:t></a:r></a:p></p:txBody></p:sp>
            </p:spTree></p:cSld>
          </p:sld>
        '''),
        'ppt/notesSlides/notesSlide2.xml': _utf8('''
          <p:notes xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
                   xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
            <p:cSld><p:spTree>
              <p:sp><p:txBody><a:p><a:r><a:t>Mention benchmark results.</a:t></a:r></a:p></p:txBody></p:sp>
            </p:spTree></p:cSld>
          </p:notes>
        '''),
      });

      final doc = parsePptxBytes(pptxBytes, 'Deck').document;
      expect(doc.sections.length, 2);
      expect(doc.sections[0].title, 'Second');
      expect(doc.sections[0].text, contains('Mention benchmark results.'));
      expect(doc.sections[1].title, 'Tenth');
    });

    test('parses FB2 and FB2.ZIP skipping binary bloat', () {
      const fb2Xml = '''<?xml version="1.0" encoding="utf-8"?>
        <FictionBook>
          <description><title-info>
            <author><first-name>Leo</first-name><last-name>Tolstoy</last-name></author>
            <book-title>Short Story</book-title>
          </title-info></description>
          <body>
            <section>
              <title><p>Part I</p></title>
              <p>It was a bright morning.</p>
            </section>
          </body>
          <binary id="cover.jpg" content-type="image/jpeg">AAAA</binary>
        </FictionBook>
      ''';

      final plainDoc = parseFb2Bytes(_utf8(fb2Xml), 'Fallback').document;
      expect(plainDoc.metadata.title, 'Short Story');
      expect(plainDoc.metadata.author, 'Leo Tolstoy');
      expect(plainDoc.sections.single.title, 'Part I');
      expect(plainDoc.sections.single.text, 'It was a bright morning.');
      expect(plainDoc.fullText, isNot(contains('AAAA')));

      final zippedDoc =
          parseFb2Bytes(_buildZip({'story.fb2': _utf8(fb2Xml)}), 'Fallback')
              .document;
      expect(zippedDoc.metadata.title, 'Short Story');
      expect(zippedDoc.sections.single.text, 'It was a bright morning.');
    });

    test('parses RTF ignoring destinations and decoding unicode/hex escapes', () {
      const rtf = r'{\rtf1\ansi\deff0'
          r'{\fonttbl{\f0 Arial;}}'
          r'{\colortbl;\red0\green0\blue0;}'
          r'{\info{\title Secret Meta}}'
          r'{\*\generator IgnoredApp}'
          r"Hello\tab caf\'e9\par "
          r'Smart \u8220?quote\u8221?\line Next line.}';

      final doc = parseRtfBytes(_utf8(rtf), 'Sample').document;
      expect(doc.fullText, isNot(contains('Arial')));
      expect(doc.fullText, isNot(contains('Secret Meta')));
      expect(doc.fullText, isNot(contains('IgnoredApp')));
      expect(doc.fullText, contains('Hello café'));
      expect(doc.fullText, contains('Smart “quote”'));
      expect(doc.fullText, contains('Next line.'));
    });

    test('parses Markdown stripping syntax while keeping labels and paragraphs',
        () {
      const md = '''
---
title: Field Notes
author: Ada
---

# Heading One

Here is **bold**, *italic*, ~~old~~, `code`, and a [useful link](https://example.com).
![alt text](image.png)

> Quoted insight.

- First item
- Second item

```dart
final x = 1;
```

| Col A | Col B |
| --- | --- |
| Foo | Bar |
''';

      final doc = parseMarkdownBytes(_utf8(md), 'Fallback').document;
      expect(doc.metadata.title, 'Field Notes');
      expect(doc.metadata.author, 'Ada');
      expect(doc.fullText, contains('bold, italic, old, code, and a useful link.'));
      expect(doc.fullText, isNot(contains('https://example.com')));
      expect(doc.fullText, isNot(contains('image.png')));
      expect(doc.fullText, isNot(contains('```')));
      expect(doc.fullText, isNot(contains('| --- |')));
      expect(doc.fullText, contains('Foo Bar'));
    });

    test('parses SRT stripping indices, timestamps, HTML tags, and joining lines',
        () {
      const srt = '''
1
00:00:01,000 --> 00:00:03,500
<i>Hello</i>
world!

2
00:00:04,000 --> 00:00:06,000
<font color="#ffffff">Second &amp; final</font>
cue.
''';

      final doc = parseSrtBytes(_utf8(srt), 'Movie').document;
      expect(doc.fullText, 'Hello world!\n\nSecond & final cue.');
    });

    test('parses HTML and pretty-prints JSON', () {
      final htmlDoc = parseHtmlBytes(
        _utf8('<html><head><title>Web</title><style>p{}</style></head>'
            '<body><nav>Menu</nav><h1>Title</h1><p>Body text.</p></body></html>'),
        'Fallback',
      ).document;
      expect(htmlDoc.metadata.title, 'Title');
      expect(htmlDoc.fullText, isNot(contains('Menu')));
      expect(htmlDoc.fullText, contains('Body text.'));

      final jsonDoc = parsePlainTextBytes(
        _utf8('{"a":1,"b":[2,3]}'),
        'Data',
        format: DocumentFormat.json,
        extension: 'json',
      ).document;
      expect(jsonDoc.fullText, contains('\n  "a": 1,'));
    });
  });

  group('PDF layout reflow', () {
    test('strips repeated headers/footers and standalone page numbers', () {
      final pages = List.generate(4, (i) {
        final p = i + 1;
        return PdfPageLines(
          pageIndex: i,
          pageWidth: 600,
          pageHeight: 800,
          lines: [
            PdfLineRecord(
              text: 'Journal of Reading - Issue $p',
              left: 40,
              top: 20,
              right: 300,
              bottom: 34,
              fontSize: 9,
            ),
            PdfLineRecord(
              text: 'Content on page $p.',
              left: 40,
              top: 120,
              right: 400,
              bottom: 136,
              fontSize: 12,
            ),
            PdfLineRecord(
              text: '$p',
              left: 290,
              top: 760,
              right: 310,
              bottom: 774,
              fontSize: 9,
            ),
          ],
        );
      });

      final text = reflowPdfPages(pages);
      expect(text, isNot(contains('Journal of Reading')));
      expect(text, contains('Content on page 1.'));
      expect(text, contains('Content on page 4.'));
      expect(text.split('\n').where((l) => RegExp(r'^\d+$').hasMatch(l.trim())),
          isEmpty);
    });

    test('detects mixed-band 2-column reading order and de-wraps hyphens', () {
      const page = PdfPageLines(
        pageIndex: 0,
        pageWidth: 600,
        pageHeight: 800,
        lines: [
          // Full-width title (> 0.58 * 600 = 348)
          PdfLineRecord(
            text: 'Main Paper Title',
            left: 40,
            top: 100,
            right: 560,
            bottom: 124,
            fontSize: 18,
          ),
          // Left column (lines at same y as right column)
          PdfLineRecord(
            text: 'Left starts with algo-',
            left: 40,
            top: 160,
            right: 280,
            bottom: 174,
            fontSize: 11,
          ),
          PdfLineRecord(
            text: 'rithm and a self-',
            left: 40,
            top: 178,
            right: 280,
            bottom: 192,
            fontSize: 11,
          ),
          PdfLineRecord(
            text: 'contained anti-',
            left: 40,
            top: 196,
            right: 280,
            bottom: 210,
            fontSize: 11,
          ),
          PdfLineRecord(
            text: 'American conclusion.',
            left: 40,
            top: 214,
            right: 280,
            bottom: 228,
            fontSize: 11,
          ),
          // Right column
          PdfLineRecord(
            text: 'Right column begins',
            left: 320,
            top: 160,
            right: 560,
            bottom: 174,
            fontSize: 11,
          ),
          PdfLineRecord(
            text: 'after the left column',
            left: 320,
            top: 178,
            right: 560,
            bottom: 192,
            fontSize: 11,
          ),
          PdfLineRecord(
            text: 'finishes reading here.',
            left: 320,
            top: 196,
            right: 560,
            bottom: 210,
            fontSize: 11,
          ),
        ],
      );

      final text = reflowPdfPages([page]);
      final titleIdx = text.indexOf('Main Paper Title');
      final leftIdx = text.indexOf('algorithm');
      final rightIdx = text.indexOf('Right column begins');

      expect(titleIdx, greaterThanOrEqualTo(0));
      expect(leftIdx, greaterThan(titleIdx));
      expect(rightIdx, greaterThan(leftIdx));
      expect(text, contains('algorithm'));
      expect(text, contains('self-contained'));
      expect(text, contains('anti-American'));
    });
  });

  group('DocumentDiskCache', () {
    test('stores, reads, and evicts oldest JSON entries by LRU limit', () async {
      final tempDir = await Directory.systemTemp.createTemp('ireader_cache_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final cache = DocumentDiskCache(baseDir: tempDir, maxEntries: 2);
      ParsedDocument makeDoc(String title) => ParsedDocument(
            metadata: DocumentMetadata(
              title: title,
              format: DocumentFormat.plainText,
              pageOrSectionCount: 1,
              isReflowable: true,
            ),
            sections: [DocumentSection(title: title, text: 'Content $title')],
            fullText: 'Content $title',
            wordCount: 2,
          );

      await cache.write('k1', makeDoc('One'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await cache.write('k2', makeDoc('Two'));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      // Touch k1 so k2 becomes least-recently used.
      final k1 = await cache.read('k1');
      expect(k1?.metadata.title, 'One');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await cache.write('k3', makeDoc('Three'));

      expect(await cache.read('k1'), isNotNull);
      expect(await cache.read('k3'), isNotNull);
      expect(await cache.read('k2'), isNull);
    });
  });
}
