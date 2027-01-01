import 'dart:async';
import 'package:readability/readability.dart' as readability;

import '../../features/reader/domain/reader_engine.dart';

class ExtractedArticle {
  final String title;
  final String content;
  final String sourceUrl;
  final String? excerpt;
  final String? siteName;
  final int wordCount;
  final int estimatedMinutes;

  ExtractedArticle({
    required this.title,
    required this.content,
    required this.sourceUrl,
    this.excerpt,
    this.siteName,
  })  : wordCount = content.trim().isEmpty
            ? 0
            : content.trim().split(RegExp(r'\s+')).length,
        estimatedMinutes = content.trim().isEmpty
            ? 0
            : (content.trim().split(RegExp(r'\s+')).length / 250).ceil();
}

class ArticleExtractionResult {
  final ExtractedArticle? article;
  final String? error;

  const ArticleExtractionResult.success(this.article) : error = null;
  const ArticleExtractionResult.failure(this.error) : article = null;

  bool get isSuccess => article != null;
}

class ArticleService {
  static const Duration _timeout = Duration(seconds: 15);

  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"\x27\)\]]+',
    caseSensitive: false,
  );

  /// Extracts the first `http://` or `https://` URL found inside shared or
  /// pasted text, stripping trailing sentence punctuation.
  static String? extractFirstUrl(String input) {
    final match = _urlRegex.firstMatch(input.trim());
    if (match == null) return null;
    var url = match.group(0) ?? '';
    url = url.replaceAll(RegExp(r'[.,;:!?\]]+$'), '');
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    return url;
  }

  /// Returns true if the entire input is effectively a single web URL.
  static bool isStandaloneUrl(String input) {
    final trimmed = input.trim();
    final url = extractFirstUrl(trimmed);
    return url != null && trimmed.length <= url.length + 4;
  }

  Future<ArticleExtractionResult> extractResultFromUrl(String rawUrl) async {
    final trimmed = extractFirstUrl(rawUrl) ?? rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return const ArticleExtractionResult.failure(
        'Please enter a valid http:// or https:// URL.',
      );
    }

    try {
      final result = await readability.parseAsync(trimmed).timeout(_timeout);
      final rawContent = (result.textContent ?? '').trim();
      final cleaned = _cleanArticleBody(rawContent);
      if (cleaned.isEmpty) {
        return const ArticleExtractionResult.failure(
          'No readable article text was found on this page.',
        );
      }

      final site = (result.siteName ?? '').trim().isNotEmpty
          ? result.siteName!.trim()
          : uri.host.replaceFirst(RegExp(r'^www\.'), '');
      final title = (result.title ?? '').trim().isNotEmpty
          ? result.title!.trim()
          : site;

      return ArticleExtractionResult.success(
        ExtractedArticle(
          title: title,
          content: cleaned,
          sourceUrl: trimmed,
          excerpt: result.excerpt,
          siteName: site,
        ),
      );
    } on TimeoutException {
      return const ArticleExtractionResult.failure(
        'Timed out while loading the article. Please try again.',
      );
    } catch (e) {
      return ArticleExtractionResult.failure(
        'Failed to extract article: ${e.toString().replaceAll('Exception: ', '')}',
      );
    }
  }

  /// Cleans common web boilerplate lines while preserving paragraph structure
  /// so RSVP and Scroll views read smoothly without nav/newsletter noise.
  static String _cleanArticleBody(String raw) {
    final sanitized = sanitizeText(raw);
    const boilerplate = [
      'skip to content',
      'skip to main content',
      'cookie policy',
      'accept all cookies',
      'subscribe to our newsletter',
      'sign up for our newsletter',
      'advertisement',
      'share this article',
      'follow us on',
      'read more:',
    ];
    final lines = sanitized.split('\n');
    final kept = <String>[];
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) {
        if (kept.isNotEmpty && kept.last.isNotEmpty) kept.add('');
        continue;
      }
      final lower = t.toLowerCase();
      if (t.length < 60 && boilerplate.any(lower.contains)) continue;
      kept.add(t);
    }
    return kept.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  Future<ExtractedArticle?> extractFromUrl(String url) async {
    final res = await extractResultFromUrl(url);
    return res.article;
  }
}
