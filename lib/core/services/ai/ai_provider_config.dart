enum AiProviderType {
  gemini,
  openrouter,
  groq,
  openai,
  anthropic,
  deepseek,
  custom,
}

class AiProviderMeta {
  final AiProviderType type;
  final String id;
  final String name;
  final String shortName;
  final String badge;
  final String defaultModel;
  final String defaultBaseUrl;
  final String apiKeyUrl;
  final String keyHint;
  final List<String> setupSteps;
  final bool requiresCustomUrl;
  final bool allowsEmptyKey;

  const AiProviderMeta({
    required this.type,
    required this.id,
    required this.name,
    required this.shortName,
    required this.badge,
    required this.defaultModel,
    required this.defaultBaseUrl,
    required this.apiKeyUrl,
    required this.keyHint,
    required this.setupSteps,
    this.requiresCustomUrl = false,
    this.allowsEmptyKey = false,
  });

  static const List<AiProviderMeta> all = [
    AiProviderMeta(
      type: AiProviderType.gemini,
      id: 'gemini',
      name: 'Google Gemini',
      shortName: 'Gemini',
      badge: 'Free tier',
      defaultModel: 'gemini-2.5-flash-lite',
      defaultBaseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      apiKeyUrl: 'https://aistudio.google.com/apikey',
      keyHint: 'AIza...',
      setupSteps: [
        'Sign in to Google AI Studio using the link below.',
        'Tap "Create API key" and copy the generated key.',
        'Paste it here, tap Test, and Save. Stored encrypted on this device only.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.openrouter,
      id: 'openrouter',
      name: 'OpenRouter',
      shortName: 'OpenRouter',
      badge: 'Free models',
      defaultModel: 'openrouter/free',
      defaultBaseUrl: 'https://openrouter.ai/api/v1',
      apiKeyUrl: 'https://openrouter.ai/keys',
      keyHint: 'sk-or-v1-...',
      setupSteps: [
        'Create a free account on OpenRouter via the link below.',
        'Open Keys → Create Key and copy your sk-or-v1 key.',
        'Keep "openrouter/free" for free routing, or type any model ID.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.groq,
      id: 'groq',
      name: 'Groq',
      shortName: 'Groq',
      badge: 'Fast & free',
      defaultModel: 'openai/gpt-oss-20b',
      defaultBaseUrl: 'https://api.groq.com/openai/v1',
      apiKeyUrl: 'https://console.groq.com/keys',
      keyHint: 'gsk_...',
      setupSteps: [
        'Open Groq Console (no credit card required for free tier).',
        'Go to API Keys → Create API Key and copy the gsk_ key.',
        'Paste here, test, and save for ultra-fast responses.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.openai,
      id: 'openai',
      name: 'OpenAI',
      shortName: 'OpenAI',
      badge: 'Paid',
      defaultModel: 'gpt-4o-mini',
      defaultBaseUrl: 'https://api.openai.com/v1',
      apiKeyUrl: 'https://platform.openai.com/api-keys',
      keyHint: 'sk-...',
      setupSteps: [
        'Sign in to OpenAI Platform and ensure API billing credits exist.',
        'Go to API Keys → Create new secret key.',
        'Paste it below. Use gpt-4o-mini for lowest cost and speed.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.anthropic,
      id: 'anthropic',
      name: 'Anthropic Claude',
      shortName: 'Claude',
      badge: 'Paid',
      defaultModel: 'claude-haiku-4-5',
      defaultBaseUrl: 'https://api.anthropic.com/v1',
      apiKeyUrl: 'https://console.anthropic.com/settings/keys',
      keyHint: 'sk-ant-...',
      setupSteps: [
        'Open Anthropic Console and add API credits if needed.',
        'Navigate to Settings → API Keys → Create Key.',
        'Paste the sk-ant- key here and tap Save.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.deepseek,
      id: 'deepseek',
      name: 'DeepSeek',
      shortName: 'DeepSeek',
      badge: 'Low cost',
      defaultModel: 'deepseek-chat',
      defaultBaseUrl: 'https://api.deepseek.com/v1',
      apiKeyUrl: 'https://platform.deepseek.com/api_keys',
      keyHint: 'sk-...',
      setupSteps: [
        'Sign in to DeepSeek Platform via the link below.',
        'Create a new key under API Keys and copy it.',
        'Paste it below — uses deepseek-chat by default.',
      ],
    ),
    AiProviderMeta(
      type: AiProviderType.custom,
      id: 'custom',
      name: 'Custom (OpenAI-compatible)',
      shortName: 'Custom',
      badge: 'BYO URL',
      defaultModel: 'llama3.2',
      defaultBaseUrl: '',
      apiKeyUrl: 'https://ollama.com/download',
      keyHint: 'Optional for local servers',
      requiresCustomUrl: true,
      allowsEmptyKey: true,
      setupSteps: [
        'Enter any OpenAI-compatible base URL (e.g. https://your-host/v1 or http://192.168.1.5:11434/v1 for Ollama).',
        'Set the exact model ID served by that endpoint.',
        'Add an API key if required (leave blank for local keyless servers).',
      ],
    ),
  ];

  static AiProviderMeta fromId(String? id) {
    for (final meta in all) {
      if (meta.id == id) return meta;
    }
    return all.first;
  }

  static List<String> get allIds =>
      all.map((m) => m.id).toList(growable: false);
}
