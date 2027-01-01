import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:red_reader/core/services/ai_service.dart';

void main() {
  group('AiProviderMeta registry', () {
    test('defines all 7 providers with setup guides and key URLs', () {
      expect(AiProviderMeta.all.length, 7);
      for (final meta in AiProviderMeta.all) {
        expect(meta.defaultModel, isNotEmpty);
        expect(meta.apiKeyUrl.startsWith('https://'), isTrue);
        expect(meta.setupSteps.length, greaterThanOrEqualTo(3));
      }
    });
  });

  group('AiErrorMapper', () {
    test('maps common status codes and exceptions cleanly', () {
      expect(
        AiErrorMapper.fromStatusCode(401, providerName: 'OpenAI'),
        contains('Invalid or unauthorized'),
      );
      expect(
        AiErrorMapper.fromStatusCode(429, providerName: 'Groq'),
        contains('rate limit'),
      );
      expect(
        AiErrorMapper.fromStatusCode(404, providerName: 'OpenRouter'),
        contains('unavailable'),
      );
      expect(
        AiErrorMapper.fromStatusCode(503, providerName: 'Gemini'),
        contains('temporarily unavailable'),
      );
      expect(
        AiErrorMapper.friendly(TimeoutException('late'), providerName: 'Claude'),
        contains('too long'),
      );
      expect(
        AiErrorMapper.friendly(
          const SocketException('offline'),
          providerName: 'Gemini',
        ),
        contains('No internet'),
      );
      expect(
        AiErrorMapper.friendly(const FormatException('bad'), providerName: 'AI'),
        contains('unexpected response'),
      );
    });

    test('scrubs API keys from error messages', () {
      const secret = 'AIzaSySecretKey123456';
      final scrubbed = AiErrorMapper.friendly(
        Exception('Failed for $secret and ?key=OtherKey999'),
        apiKeyToScrub: secret,
      );
      expect(scrubbed, isNot(contains(secret)));
      expect(scrubbed, isNot(contains('OtherKey999')));
    });
  });

  group('AIService client factory', () {
    test('builds expected client type per provider and enforces keys', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(aiServiceProvider);

      expect(
        service.buildClient(meta: AiProviderMeta.fromId('gemini'), apiKey: ''),
        isNull,
      );
      expect(
        service.buildClient(
          meta: AiProviderMeta.fromId('gemini'),
          apiKey: 'test-key',
        ),
        isA<GeminiClient>(),
      );
      expect(
        service.buildClient(
          meta: AiProviderMeta.fromId('anthropic'),
          apiKey: 'sk-ant-test',
        ),
        isA<AnthropicClient>(),
      );
      expect(
        service.buildClient(
          meta: AiProviderMeta.fromId('openrouter'),
          apiKey: 'sk-or-test',
        ),
        isA<OpenAiCompatibleClient>(),
      );
      expect(
        service.buildClient(
          meta: AiProviderMeta.fromId('custom'),
          apiKey: '',
          customBaseUrl: 'http://192.168.1.10:11434/v1',
        ),
        isA<OpenAiCompatibleClient>(),
      );
    });
  });
}
