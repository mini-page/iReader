import 'dart:async';
import 'dart:io';

/// User-facing exception thrown by all AI providers with readable wording.
class AiException implements Exception {
  final String message;
  final int? statusCode;

  const AiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Converts raw HTTP codes and Dart exceptions into calm, actionable messages
/// while ensuring API keys are never echoed in errors.
class AiErrorMapper {
  static String scrubSecret(String text, String? secret) {
    var out = text;
    if (secret != null && secret.trim().length >= 6) {
      out = out.replaceAll(secret.trim(), '•••');
    }
    // Redact common bearer/key query patterns defensively.
    out = out.replaceAll(RegExp(r'key=[A-Za-z0-9_\-]+'), 'key=•••');
    return out;
  }

  static String fromStatusCode(
    int statusCode, {
    required String providerName,
    String? serverDetail,
    String? apiKeyToScrub,
  }) {
    final cleanDetail = serverDetail == null
        ? ''
        : scrubSecret(serverDetail.trim(), apiKeyToScrub);
    final lower = cleanDetail.toLowerCase();

    if (statusCode == 401 || statusCode == 403 || lower.contains('api key')) {
      return 'Invalid or unauthorized $providerName API key. Please check your key in AI Settings.';
    }
    if (statusCode == 429 ||
        lower.contains('quota') ||
        lower.contains('rate limit')) {
      return '$providerName rate limit or quota reached. Wait a moment or switch provider/model.';
    }
    if (statusCode == 404 ||
        lower.contains('model not found') ||
        lower.contains('does not exist')) {
      return 'That model is unavailable on $providerName. Update the model name in AI Settings.';
    }
    if (statusCode == 400) {
      if (cleanDetail.isNotEmpty && cleanDetail.length < 120) {
        return '$providerName rejected the request: $cleanDetail';
      }
      return '$providerName rejected the request. Check your model name and input length.';
    }
    if (statusCode >= 500) {
      return '$providerName is temporarily unavailable (HTTP $statusCode). Please try again shortly.';
    }
    return cleanDetail.isNotEmpty && cleanDetail.length < 140
        ? '$providerName error ($statusCode): $cleanDetail'
        : '$providerName returned an unexpected error (HTTP $statusCode).';
  }

  static String friendly(
    Object error, {
    String providerName = 'AI provider',
    String? apiKeyToScrub,
  }) {
    if (error is AiException) {
      return scrubSecret(error.message, apiKeyToScrub);
    }
    if (error is TimeoutException) {
      return '$providerName took too long to respond. Check your connection and try again.';
    }
    if (error is SocketException || error is HttpException) {
      return 'No internet connection or could not reach $providerName. Try again when online.';
    }
    if (error is FormatException) {
      return 'Received an unexpected response from $providerName. Double-check the base URL and model.';
    }

    final raw = scrubSecret(
      error.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
      apiKeyToScrub,
    );
    final lower = raw.toLowerCase();
    if (lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('network is unreachable')) {
      return 'Could not connect to $providerName. Check your internet connection or server URL.';
    }
    if (lower.contains('timeout')) {
      return '$providerName timed out. Please try again.';
    }
    return raw.length > 160 ? '${raw.substring(0, 157)}...' : raw;
  }
}
