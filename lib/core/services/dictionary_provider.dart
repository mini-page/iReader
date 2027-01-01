import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/dictionary_service.dart';

final dictionaryServiceProvider = Provider((ref) => DictionaryService());

final wordLookupProvider =
    FutureProvider.family<DictionaryEntry?, String>((ref, word) async {
  final normalized = word
      .replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), '')
      .trim()
      .toLowerCase();
  if (normalized.isEmpty) return null;
  final service = ref.read(dictionaryServiceProvider);
  return service.lookup(normalized);
});

