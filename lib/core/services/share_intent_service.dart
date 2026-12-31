import 'dart:async';
import 'package:flutter/services.dart';

class IncomingSharePayload {
  final String type; // 'text' or 'file'
  final String value;
  final String? fileName;

  const IncomingSharePayload({
    required this.type,
    required this.value,
    this.fileName,
  });
}

/// Receives Android `ACTION_SEND` (text/plain) and `ACTION_VIEW` (documents)
/// intents directly via a lightweight platform channel (no clipboard access).
class ShareIntentService {
  ShareIntentService._();

  static const _channel = MethodChannel('com.ireader.app/share_intent');
  static final _controller = StreamController<IncomingSharePayload>.broadcast();

  static Stream<IncomingSharePayload> get stream => _controller.stream;
  static bool _initialized = false;

  static void initialize() {
    if (_initialized) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingShare') {
        final payload = _parse(call.arguments);
        if (payload != null) _controller.add(payload);
      }
    });
  }

  static Future<IncomingSharePayload?> consumeInitialShare() async {
    try {
      final result = await _channel.invokeMethod<dynamic>('getInitialShare');
      return _parse(result);
    } catch (_) {
      return null;
    }
  }

  static IncomingSharePayload? _parse(dynamic raw) {
    if (raw is! Map) return null;
    final type = raw['type']?.toString();
    final value = raw['value']?.toString();
    if (type == null || value == null || value.trim().isEmpty) return null;
    return IncomingSharePayload(
      type: type,
      value: value,
      fileName: raw['fileName']?.toString(),
    );
  }
}
