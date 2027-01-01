import 'dart:math' as math;

import 'text_decoding.dart';

/// Backend-agnostic representation of an extracted PDF text line.
class PdfLineRecord {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double fontSize;

  const PdfLineRecord({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.fontSize = 0,
  });

  double get width => (right - left).abs();
  double get height => (bottom - top).abs();
  double get centerX => (left + right) / 2.0;
}

class PdfPageLines {
  final int pageIndex;
  final double pageWidth;
  final double pageHeight;
  final List<PdfLineRecord> lines;

  const PdfPageLines({
    required this.pageIndex,
    required this.pageWidth,
    required this.pageHeight,
    required this.lines,
  });
}

class _OrderedLine {
  final PdfLineRecord record;
  final int bandId;
  final int columnId;

  const _OrderedLine({
    required this.record,
    required this.bandId,
    required this.columnId,
  });
}

class _LineBand {
  final List<PdfLineRecord> lines;
  final bool isSpan;

  const _LineBand({required this.lines, required this.isSpan});
}

const Set<String> _preservedCompoundPrefixes = {
  'self',
  'well',
  'co',
  'multi',
  'non',
  'half',
  'vice',
  'cross',
  'quasi',
  'pseudo',
};

final RegExp _pageNumberRegex = RegExp(
  r'^(?:\d{1,5}|page\s+\d+(?:\s+of\s+\d+)?|\d+\s*/\s*\d+|'
  r'[-–—]\s*\d+\s*[-–—]|[ivxlcdm]{1,6})$',
  caseSensitive: false,
);

final RegExp _listStartRegex = RegExp(
  r'^(?:[•▪◦‣–—]|\d{1,3}[\.\)]|\([a-zA-Z0-9]{1,3}\))\s+',
);

final RegExp _trailingHyphenRegex = RegExp(r'([A-Za-z]+)([-\u2010])\s*$');
final RegExp _startsWithLetterRegex = RegExp(r'^[A-Za-z]');
final RegExp _startsWithUpperRegex = RegExp(r'^[A-Z]');
final RegExp _startsWithLowerRegex = RegExp(r'^[a-z]');
final RegExp _endsWithSentenceRegex = RegExp(r'[.!?]["\x27\)\]]*$');

/// Reflows extracted PDF lines across pages by stripping running headers and
/// footers, detecting mixed-band two-column reading order, merging lines into
/// paragraphs, and de-wrapping end-of-line hyphens.
String reflowPdfPages(List<PdfPageLines> pages) {
  if (pages.isEmpty) return '';

  final headerDropKeys = _collectRepeatedMarginKeys(pages, isHeader: true);
  final footerDropKeys = _collectRepeatedMarginKeys(pages, isHeader: false);

  final orderedLines = <_OrderedLine>[];
  var nextBandId = 0;

  for (final page in pages) {
    final filtered = _filterPageLines(page, headerDropKeys, footerDropKeys);
    if (filtered.isEmpty) continue;

    final pageOrdered = _orderPageLines(filtered, page.pageWidth, nextBandId);
    orderedLines.addAll(pageOrdered.lines);
    nextBandId = pageOrdered.nextBandId;
  }

  if (orderedLines.isEmpty) return '';

  return _mergeOrderedLinesIntoParagraphs(orderedLines);
}

Set<String> _collectRepeatedMarginKeys(
  List<PdfPageLines> pages, {
  required bool isHeader,
}) {
  if (pages.length < 4) return const {};

  final counts = <String, Set<int>>{};
  for (final page in pages) {
    if (page.pageHeight <= 0) continue;
    for (final line in page.lines) {
      final trimmed = line.text.trim();
      if (trimmed.isEmpty) continue;
      final inZone = isHeader
          ? line.top <= page.pageHeight * 0.10
          : line.bottom >= page.pageHeight * 0.90;
      if (!inZone) continue;

      final key = _normalizeMarginKey(trimmed);
      if (key.isEmpty) continue;
      counts.putIfAbsent(key, () => <int>{}).add(page.pageIndex);
    }
  }

  final threshold = pages.length * 0.40;
  final drop = <String>{};
  for (final entry in counts.entries) {
    if (entry.value.length >= 2 && entry.value.length >= threshold) {
      drop.add(entry.key);
    }
  }
  return drop;
}

String _normalizeMarginKey(String input) {
  return cleanWhitespace(input).replaceAll(RegExp(r'\d+'), '#').toLowerCase();
}

List<PdfLineRecord> _filterPageLines(
  PdfPageLines page,
  Set<String> headerDropKeys,
  Set<String> footerDropKeys,
) {
  final kept = <PdfLineRecord>[];
  final hasHeight = page.pageHeight > 0;

  for (final line in page.lines) {
    final cleaned = line.text.replaceAll('\u00A0', ' ').trim();
    if (cleaned.isEmpty) continue;

    final inHeader = hasHeight && line.top <= page.pageHeight * 0.10;
    final inFooter = hasHeight && line.bottom >= page.pageHeight * 0.90;

    if (inHeader || inFooter) {
      if (_pageNumberRegex.hasMatch(cleaned)) continue;
      final key = _normalizeMarginKey(cleaned);
      if (inHeader && headerDropKeys.contains(key)) continue;
      if (inFooter && footerDropKeys.contains(key)) continue;
    }

    kept.add(PdfLineRecord(
      text: cleaned,
      left: line.left,
      top: line.top,
      right: line.right,
      bottom: line.bottom,
      fontSize: line.fontSize,
    ));
  }

  return kept;
}

({List<_OrderedLine> lines, int nextBandId}) _orderPageLines(
  List<PdfLineRecord> lines,
  double pageWidth,
  int startBandId,
) {
  final sorted = List<PdfLineRecord>.from(lines)
    ..sort((a, b) {
      final dy = a.top.compareTo(b.top);
      return dy != 0 ? dy : a.left.compareTo(b.left);
    });

  if (pageWidth <= 0) {
    return (
      lines: [
        for (final r in sorted)
          _OrderedLine(record: r, bandId: startBandId, columnId: 0),
      ],
      nextBandId: startBandId + 1,
    );
  }

  // Split into contiguous bands separated by full-width spanning lines.
  final bands = <_LineBand>[];
  var current = <PdfLineRecord>[];
  final spanThreshold = pageWidth * 0.58;

  for (final line in sorted) {
    final isFullWidth = line.width > spanThreshold;
    if (isFullWidth) {
      if (current.isNotEmpty) {
        bands.add(_LineBand(lines: current, isSpan: false));
        current = <PdfLineRecord>[];
      }
      bands.add(_LineBand(lines: [line], isSpan: true));
    } else {
      current.add(line);
    }
  }
  if (current.isNotEmpty) {
    bands.add(_LineBand(lines: current, isSpan: false));
  }

  final out = <_OrderedLine>[];
  var bandId = startBandId;

  for (final band in bands) {
    if (band.isSpan) {
      out.add(_OrderedLine(record: band.lines.first, bandId: bandId, columnId: 0));
      bandId++;
      continue;
    }

    final split = _detectTwoColumnSplit(band.lines, pageWidth);
    if (split != null) {
      final leftCol = List<PdfLineRecord>.from(split.left)
        ..sort((a, b) {
          final dy = a.top.compareTo(b.top);
          return dy != 0 ? dy : a.left.compareTo(b.left);
        });
      final rightCol = List<PdfLineRecord>.from(split.right)
        ..sort((a, b) {
          final dy = a.top.compareTo(b.top);
          return dy != 0 ? dy : a.left.compareTo(b.left);
        });

      for (final line in leftCol) {
        out.add(_OrderedLine(record: line, bandId: bandId, columnId: 0));
      }
      for (final line in rightCol) {
        out.add(_OrderedLine(record: line, bandId: bandId, columnId: 1));
      }
    } else {
      for (final line in band.lines) {
        out.add(_OrderedLine(record: line, bandId: bandId, columnId: 0));
      }
    }
    bandId++;
  }

  return (lines: out, nextBandId: bandId);
}

({List<PdfLineRecord> left, List<PdfLineRecord> right})? _detectTwoColumnSplit(
  List<PdfLineRecord> lines,
  double pageWidth,
) {
  if (lines.length < 6) return null;

  final minGutter = pageWidth * 0.38;
  final maxGutter = pageWidth * 0.62;
  final steps = 24;
  final stepSize = (maxGutter - minGutter) / steps;
  final mid = pageWidth * 0.50;

  double bestScore = -1;
  List<PdfLineRecord>? bestLeft;
  List<PdfLineRecord>? bestRight;

  for (var i = 0; i <= steps; i++) {
    final gutter = minGutter + (i * stepSize);
    final left = <PdfLineRecord>[];
    final right = <PdfLineRecord>[];
    var crossed = false;
    double maxLeftRight = -double.infinity;
    double minRightLeft = double.infinity;

    for (final line in lines) {
      if (line.right <= gutter) {
        left.add(line);
        if (line.right > maxLeftRight) maxLeftRight = line.right;
      } else if (line.left >= gutter) {
        right.add(line);
        if (line.left < minRightLeft) minRightLeft = line.left;
      } else {
        crossed = true;
        break;
      }
    }

    if (crossed || left.length < 3 || right.length < 3) continue;

    final gap = minRightLeft - maxLeftRight;
    // Prefer wider clean gutters closer to page center.
    final score = gap - ((gutter - mid).abs() * 0.1);
    if (score > bestScore) {
      bestScore = score;
      bestLeft = left;
      bestRight = right;
    }
  }

  if (bestLeft == null || bestRight == null) return null;
  return (left: bestLeft, right: bestRight);
}

String _mergeOrderedLinesIntoParagraphs(List<_OrderedLine> lines) {
  final heights = <double>[];
  for (final item in lines) {
    final h = item.record.height > 0
        ? item.record.height
        : item.record.fontSize;
    if (h > 0) heights.add(h);
  }
  final medianHeight = heights.isEmpty ? 12.0 : _median(heights);

  final gaps = <double>[];
  for (var i = 1; i < lines.length; i++) {
    final prev = lines[i - 1];
    final curr = lines[i];
    if (prev.bandId != curr.bandId || prev.columnId != curr.columnId) continue;
    final dy = curr.record.top - prev.record.bottom;
    if (dy > 0 && dy < medianHeight * 2.5) {
      gaps.add(dy);
    }
  }
  final rawMedianGap = gaps.isEmpty ? medianHeight * 0.35 : _median(gaps);
  final medianGap = rawMedianGap.clamp(medianHeight * 0.05, medianHeight * 1.5);

  // Estimate column right edge per (bandId, columnId) for short-line breaks.
  final columnWidthByKey = <int, double>{};
  final columnCountByKey = <int, int>{};
  for (final item in lines) {
    final key = (item.bandId << 2) | item.columnId;
    final existing = columnWidthByKey[key] ?? 0;
    if (item.record.width > existing) {
      columnWidthByKey[key] = item.record.width;
    }
    columnCountByKey[key] = (columnCountByKey[key] ?? 0) + 1;
  }

  final paragraphs = <String>[];
  final buffer = StringBuffer();
  _OrderedLine? prevItem;

  void flush() {
    final text = cleanWhitespace(buffer.toString().replaceAll('\u00AD', ''));
    if (text.isNotEmpty) paragraphs.add(text);
    buffer.clear();
  }

  for (final currItem in lines) {
    final curr = currItem.record;
    if (prevItem == null) {
      buffer.write(curr.text);
      prevItem = currItem;
      continue;
    }

    final prev = prevItem.record;
    final sameColumn = prevItem.bandId == currItem.bandId &&
        prevItem.columnId == currItem.columnId;

    // Merge split fragments lying on the same horizontal baseline.
    if (sameColumn &&
        (curr.top - prev.top).abs() <= medianHeight * 0.35 &&
        curr.left >= prev.right - medianHeight * 0.5) {
      buffer.write(' ');
      buffer.write(curr.text);
      prevItem = currItem;
      continue;
    }

    final newParagraph = _shouldBreakParagraph(
      prevItem: prevItem,
      currItem: currItem,
      sameColumn: sameColumn,
      medianHeight: medianHeight,
      medianGap: medianGap,
      columnWidthByKey: columnWidthByKey,
      columnCountByKey: columnCountByKey,
    );

    if (newParagraph) {
      flush();
      buffer.write(curr.text);
    } else {
      final joined = _joinWithHyphenHandling(buffer.toString(), curr.text);
      buffer
        ..clear()
        ..write(joined);
    }

    prevItem = currItem;
  }

  flush();
  return paragraphs.join('\n\n');
}

bool _shouldBreakParagraph({
  required _OrderedLine prevItem,
  required _OrderedLine currItem,
  required bool sameColumn,
  required double medianHeight,
  required double medianGap,
  required Map<int, double> columnWidthByKey,
  required Map<int, int> columnCountByKey,
}) {
  final prev = prevItem.record;
  final curr = currItem.record;

  if (!sameColumn) {
    // Allow hyphenated or clearly mid-sentence wraps across columns.
    final prevContinues = _trailingHyphenRegex.hasMatch(prev.text) ||
        prev.text.endsWith('\u00AD') ||
        (!_endsWithSentenceRegex.hasMatch(prev.text) &&
            _startsWithLowerRegex.hasMatch(curr.text));
    return !prevContinues;
  }

  final dy = curr.top - prev.bottom;
  if (dy > math.max(medianGap * 1.65, medianHeight * 0.75)) {
    return true;
  }

  if (prev.fontSize > 0 && curr.fontSize > 0) {
    final minFont = math.min(prev.fontSize, curr.fontSize);
    if ((curr.fontSize - prev.fontSize).abs() / minFont > 0.15) {
      return true;
    }
  }

  if (_listStartRegex.hasMatch(curr.text)) {
    return true;
  }

  final key = (prevItem.bandId << 2) | prevItem.columnId;
  final colWidth = columnWidthByKey[key] ?? 0;
  final colCount = columnCountByKey[key] ?? 0;
  if (colCount >= 2 &&
      colWidth > 0 &&
      _endsWithSentenceRegex.hasMatch(prev.text) &&
      prev.width < colWidth * 0.72) {
    return true;
  }

  return false;
}

String _joinWithHyphenHandling(String leftText, String rightText) {
  final right = rightText.trimLeft();
  if (right.isEmpty) return leftText;

  // Soft hyphen at end of line: remove and join directly.
  if (leftText.endsWith('\u00AD')) {
    return '${leftText.substring(0, leftText.length - 1)}$right';
  }

  final match = _trailingHyphenRegex.firstMatch(leftText);
  if (match != null && _startsWithLetterRegex.hasMatch(right)) {
    final prefix = match.group(1)!.toLowerCase();
    final keepHyphen = _startsWithUpperRegex.hasMatch(right) ||
        _preservedCompoundPrefixes.contains(prefix);
    if (keepHyphen) {
      return '${leftText.trimRight()}$right';
    }
    final trimmedLeft = leftText.trimRight();
    return '${trimmedLeft.substring(0, trimmedLeft.length - 1)}$right';
  }

  return '$leftText $right';
}

double _median(List<double> values) {
  final sorted = List<double>.from(values)..sort();
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  return (sorted[mid - 1] + sorted[mid]) / 2.0;
}
