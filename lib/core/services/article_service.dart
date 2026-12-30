import 'dart:async';
import 'package:readability/readability.dart' as readability;

class ExtractedArticle {
  final String title;
  final String content;
  final String? excerpt;
  final String? siteName;

  ExtractedArticle({
    required this.title,
    required this.content,
    this.excerpt,
    this.siteName,
  });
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

  Future<ArticleExtractionResult> extractResultFromUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
      return const ArticleExtractionResult.failure(
        'Please enter a valid http:// or https:// URL.',
      );
    }

    try {
      final result = await readability.parseAsync(trimmed).timeout(_timeout);
      final content = (result.textContent ?? '').trim();
      if (content.isEmpty) {
        return const ArticleExtractionResult.failure(
          'No readable article text was found on this page.',
        );
      }

      return ArticleExtractionResult.success(
        ExtractedArticle(
          title: (result.title ?? '').trim().isEmpty ? 'Untitled' : result.title!.trim(),
          content: content,
          excerpt: result.excerpt,
          siteName: result.siteName,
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

  Future<ExtractedArticle?> extractFromUrl(String url) async {
    final res = await extractResultFromUrl(url);
    return res.article;
  }
}
