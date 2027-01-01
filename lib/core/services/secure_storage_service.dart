import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  final _storage = const FlutterSecureStorage();

  static const _activeProviderKey = 'ai_active_provider';
  static const _customBaseUrlKey = 'ai_custom_base_url';

  // Legacy key names kept for backwards compatibility with existing installs.
  static const _openAiKey = 'openai_api_key';
  static const _geminiKey = 'gemini_api_key';
  static const _groqKey = 'groq_api_key';

  String _keySlot(String providerId) {
    switch (providerId) {
      case 'gemini':
        return _geminiKey;
      case 'openai':
        return _openAiKey;
      case 'groq':
        return _groqKey;
      default:
        return '${providerId}_api_key';
    }
  }

  String _modelSlot(String providerId) => '${providerId}_model_id';

  Future<void> saveActiveProvider(String providerId) =>
      _storage.write(key: _activeProviderKey, value: providerId);

  Future<String?> getActiveProvider() =>
      _storage.read(key: _activeProviderKey);

  Future<void> saveApiKey(String providerId, String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      return _storage.delete(key: _keySlot(providerId));
    }
    return _storage.write(key: _keySlot(providerId), value: trimmed);
  }

  Future<String?> getApiKey(String providerId) =>
      _storage.read(key: _keySlot(providerId));

  Future<void> deleteApiKey(String providerId) =>
      _storage.delete(key: _keySlot(providerId));

  Future<void> saveModelOverride(String providerId, String model) {
    final trimmed = model.trim();
    if (trimmed.isEmpty) {
      return _storage.delete(key: _modelSlot(providerId));
    }
    return _storage.write(key: _modelSlot(providerId), value: trimmed);
  }

  Future<String?> getModelOverride(String providerId) =>
      _storage.read(key: _modelSlot(providerId));

  Future<void> saveCustomBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return _storage.delete(key: _customBaseUrlKey);
    }
    return _storage.write(key: _customBaseUrlKey, value: trimmed);
  }

  Future<String?> getCustomBaseUrl() =>
      _storage.read(key: _customBaseUrlKey);

  Future<Map<String, bool>> getConfiguredKeyMap(List<String> providerIds) async {
    final result = <String, bool>{};
    for (final id in providerIds) {
      final key = await getApiKey(id);
      result[id] = key != null && key.trim().isNotEmpty;
    }
    return result;
  }

  // Legacy convenience wrappers retained for backwards compatibility.
  Future<void> saveOpenAiKey(String key) => saveApiKey('openai', key);
  Future<String?> getOpenAiKey() => getApiKey('openai');

  Future<void> saveGeminiKey(String key) => saveApiKey('gemini', key);
  Future<String?> getGeminiKey() => getApiKey('gemini');

  Future<void> saveGroqKey(String key) => saveApiKey('groq', key);
  Future<String?> getGroqKey() => getApiKey('groq');

  Future<void> deleteAll() => _storage.deleteAll();
}

final secureStorageProvider = Provider((ref) => SecureStorageService());
