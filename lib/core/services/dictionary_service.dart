import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class DictionaryEntry {
  final String word;
  final String? phonetic;
  final List<Meaning> meanings;
  final String? audioUrl;

  DictionaryEntry({
    required this.word,
    this.phonetic,
    required this.meanings,
    this.audioUrl,
  });

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) {
    String? audio;
    final phonetics = json['phonetics'] as List?;
    if (phonetics != null && phonetics.isNotEmpty) {
      for (final p in phonetics) {
        if (p is Map && p['audio'] != null && p['audio'].toString().isNotEmpty) {
          audio = p['audio'].toString();
          break;
        }
      }
    }

    return DictionaryEntry(
      word: json['word']?.toString() ?? '',
      phonetic: json['phonetic']?.toString(),
      meanings: (json['meanings'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Meaning.fromJson)
          .toList(),
      audioUrl: audio,
    );
  }
}

class Meaning {
  final String partOfSpeech;
  final List<Definition> definitions;
  final List<String> synonyms;

  Meaning({
    required this.partOfSpeech,
    required this.definitions,
    required this.synonyms,
  });

  factory Meaning.fromJson(Map<String, dynamic> json) {
    return Meaning(
      partOfSpeech: json['partOfSpeech']?.toString() ?? '',
      definitions: (json['definitions'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Definition.fromJson)
          .toList(),
      synonyms: (json['synonyms'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class Definition {
  final String definition;
  final String? example;

  Definition({required this.definition, this.example});

  factory Definition.fromJson(Map<String, dynamic> json) {
    return Definition(
      definition: json['definition']?.toString() ?? '',
      example: json['example']?.toString(),
    );
  }
}

class DictionaryService {
  static const _baseUrl = 'https://api.dictionaryapi.dev/api/v2/entries/en';
  static const Duration _timeout = Duration(seconds: 10);

  Future<DictionaryEntry?> lookup(String word) async {
    final encoded = Uri.encodeComponent(word.trim().toLowerCase());
    if (encoded.isEmpty) return null;
    try {
      final response =
          await http.get(Uri.parse('$_baseUrl/$encoded')).timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List && decoded.isNotEmpty) {
          final first = decoded[0];
          if (first is Map<String, dynamic>) {
            return DictionaryEntry.fromJson(first);
          }
        }
      }
    } catch (_) {
      // Offline / timeout handled cleanly by callers.
    }
    return null;
  }
}
