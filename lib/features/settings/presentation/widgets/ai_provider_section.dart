import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:red_reader/core/services/ai_service.dart';
import 'package:red_reader/core/services/secure_storage_service.dart';
import 'package:red_reader/core/utils/app_haptics.dart';
import 'package:red_reader/features/settings/presentation/settings_controller.dart';
import 'package:red_reader/shared/widgets/app_ui_helpers.dart';

/// Unified multi-provider BYOK AI configuration widget used inside Settings
/// and inside the in-place setup sheet launched from the missing-key popup.
class AiProviderConfigSection extends ConsumerStatefulWidget {
  final VoidCallback? onSaved;
  final bool compact;

  const AiProviderConfigSection({
    super.key,
    this.onSaved,
    this.compact = false,
  });

  @override
  ConsumerState<AiProviderConfigSection> createState() =>
      _AiProviderConfigSectionState();
}

class _AiProviderConfigSectionState
    extends ConsumerState<AiProviderConfigSection> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();

  AiProviderMeta _selected = AiProviderMeta.all.first;
  Map<String, bool> _configuredMap = const {};
  bool _obscureKey = true;
  bool _isTesting = false;
  bool _isSaving = false;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final storage = ref.read(secureStorageProvider);
    final active = await ref.read(aiServiceProvider).getActiveProviderMeta();
    final map = await storage.getConfiguredKeyMap(AiProviderMeta.allIds);
    await _loadProviderFields(active, map: map);
  }

  Future<void> _loadProviderFields(
    AiProviderMeta meta, {
    Map<String, bool>? map,
  }) async {
    final storage = ref.read(secureStorageProvider);
    final key = await storage.getApiKey(meta.id) ?? '';
    final model = await storage.getModelOverride(meta.id) ?? '';
    final customUrl =
        meta.requiresCustomUrl ? (await storage.getCustomBaseUrl() ?? '') : '';

    if (!mounted) return;
    setState(() {
      _selected = meta;
      if (map != null) _configuredMap = map;
      _keyController.text = key;
      _modelController.text = model;
      _urlController.text = customUrl;
      _statusMessage = null;
      _statusIsError = false;
      _loaded = true;
    });
  }

  Future<void> _selectProvider(AiProviderMeta meta) async {
    AppHaptics.select();
    await _loadProviderFields(meta);
  }

  Future<void> _openApiKeyUrl() async {
    final uri = Uri.tryParse(_selected.apiKeyUrl);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        AppToast.show(context, 'Could not open link in browser.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(context, 'Could not open link in browser.', isError: true);
      }
    }
  }

  Future<void> _testKey() async {
    FocusScope.of(context).unfocus();
    final key = _keyController.text.trim();
    final model = _modelController.text.trim();
    final url = _urlController.text.trim();

    if (!_selected.allowsEmptyKey && key.isEmpty) {
      setState(() {
        _statusMessage = 'Paste your ${_selected.shortName} API key first.';
        _statusIsError = true;
      });
      return;
    }
    if (_selected.requiresCustomUrl && url.isEmpty) {
      setState(() {
        _statusMessage = 'Enter a base URL (e.g. https://host/v1) first.';
        _statusIsError = true;
      });
      return;
    }

    final client = ref.read(aiServiceProvider).buildClient(
          meta: _selected,
          apiKey: key,
          modelOverride: model.isEmpty ? null : model,
          customBaseUrl: url.isEmpty ? null : url,
        );
    if (client == null) {
      setState(() {
        _statusMessage = 'Invalid provider configuration.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });

    try {
      await client.testConnection();
      if (!mounted) return;
      AppHaptics.confirm();
      setState(() {
        _isTesting = false;
        _statusMessage =
            'Connected to ${_selected.shortName} (${client.modelName})!';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTesting = false;
        _statusMessage = AiErrorMapper.friendly(
          e,
          providerName: _selected.name,
          apiKeyToScrub: key,
        );
        _statusIsError = true;
      });
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final key = _keyController.text.trim();
    final model = _modelController.text.trim();
    final url = _urlController.text.trim();

    if (_selected.requiresCustomUrl && url.isEmpty) {
      setState(() {
        _statusMessage = 'Please enter a valid OpenAI-compatible base URL.';
        _statusIsError = true;
      });
      return;
    }

    setState(() => _isSaving = true);
    final storage = ref.read(secureStorageProvider);
    await storage.saveActiveProvider(_selected.id);
    await storage.saveApiKey(_selected.id, key);
    await storage.saveModelOverride(_selected.id, model);
    if (_selected.requiresCustomUrl) {
      await storage.saveCustomBaseUrl(url);
    }
    final map = await storage.getConfiguredKeyMap(AiProviderMeta.allIds);
    if (!mounted) return;

    AppHaptics.confirm();
    setState(() {
      _configuredMap = map;
      _isSaving = false;
      _statusMessage = key.isEmpty && !_selected.allowsEmptyKey
          ? '${_selected.shortName} key removed.'
          : 'Saved ${_selected.shortName} as your active AI provider.';
      _statusIsError = false;
    });
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Color(ref.watch(settingsProvider).orpColorValue);
    final onAccent =
        accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : Colors.black;
    final fieldBg = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.045);

    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    return Padding(
      padding: EdgeInsets.all(widget.compact ? 0 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.sparkles, color: accent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Provider & API Key',
                  style: GoogleFonts.lexend(
                    color: onSurface,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _selected.badge,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Bring your own key — encrypted locally on this device only.',
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.48),
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 14),

          // Provider selector pills
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: AiProviderMeta.all.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final meta = AiProviderMeta.all[i];
                final isSelected = meta.id == _selected.id;
                final hasKey = _configuredMap[meta.id] == true;
                return GestureDetector(
                  onTap: () => _selectProvider(meta),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? accent
                          : onSurface.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasKey) ...[
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? onAccent
                                  : const Color(0xFF34C759),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          meta.shortName,
                          style: TextStyle(
                            color: isSelected
                                ? onAccent
                                : onSurface.withValues(alpha: 0.78),
                            fontSize: 12,
                            fontWeight:
                                isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          // Custom base URL input (when Custom selected)
          if (_selected.requiresCustomUrl) ...[
            Container(
              decoration: BoxDecoration(
                color: fieldBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                style: TextStyle(color: onSurface, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Base URL (e.g. http://192.168.1.5:11434/v1)',
                  hintStyle:
                      TextStyle(color: onSurface.withValues(alpha: 0.34)),
                  prefixIcon: Icon(
                    LucideIcons.globe,
                    size: 16,
                    color: onSurface.withValues(alpha: 0.45),
                  ),
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // API key field
          Container(
            decoration: BoxDecoration(
              color: fieldBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TextField(
              controller: _keyController,
              obscureText: _obscureKey,
              style: TextStyle(color: onSurface, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: '${_selected.shortName} key (${_selected.keyHint})',
                hintStyle: TextStyle(color: onSurface.withValues(alpha: 0.34)),
                prefixIcon: Icon(
                  LucideIcons.keyRound,
                  size: 16,
                  color: onSurface.withValues(alpha: 0.45),
                ),
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'Show key' : 'Hide key',
                  icon: Icon(
                    _obscureKey ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 16,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
                border: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Optional model override field
          Container(
            decoration: BoxDecoration(
              color: fieldBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TextField(
              controller: _modelController,
              style: TextStyle(color: onSurface, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Model (default: ${_selected.defaultModel})',
                hintStyle: TextStyle(color: onSurface.withValues(alpha: 0.34)),
                prefixIcon: Icon(
                  LucideIcons.cpu,
                  size: 16,
                  color: onSurface.withValues(alpha: 0.45),
                ),
                border: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Direct API key portal link
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _openApiKeyUrl,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.externalLink, size: 13, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    _selected.requiresCustomUrl
                        ? 'Download Ollama / docs'
                        : 'Get ${_selected.shortName} API key',
                    style: TextStyle(
                      color: accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Collapsible setup guide
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 10),
              dense: true,
              iconColor: onSurface.withValues(alpha: 0.55),
              collapsedIconColor: onSurface.withValues(alpha: 0.45),
              title: Text(
                'How to get a ${_selected.shortName} key',
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.72),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.035),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < _selected.setupSteps.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom:
                                i == _selected.setupSteps.length - 1 ? 0 : 6,
                          ),
                          child: Text(
                            '${i + 1}. ${_selected.setupSteps[i]}',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.68),
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_statusMessage != null) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: (_statusIsError ? accent : const Color(0xFF34C759))
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _statusIsError ? accent : const Color(0xFF34C759),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Test & Save actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: onSurface.withValues(alpha: 0.14)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isTesting || _isSaving ? null : _testKey,
                  icon: _isTesting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(LucideIcons.plugZap,
                          size: 15, color: onSurface.withValues(alpha: 0.8)),
                  label: Text(
                    _isTesting ? 'Testing...' : 'Test Key',
                    style: TextStyle(
                      color: onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isSaving ? null : _save,
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: Text(
                    _isSaving ? 'Saving...' : 'Save & Use',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
