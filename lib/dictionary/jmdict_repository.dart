import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../data/local_learning_store.dart';
import '../study/learning_language.dart';

class JmDictRepository {
  JmDictRepository(this._store);

  static final Uri sourceUri = Uri.parse(
    'https://www.edrdg.org/pub/Nihongo/JMdict_e_NG.gz',
  );

  /// The other languages' dictionaries, built by tool/build_dictionaries.py.
  static Uri packedUri(String code) => Uri.parse(
    'https://github.com/MisterB0/tutor-app/releases/download/dictionaries-v1/dictionary-$code.jsonl.gz',
  );

  final LocalLearningStore _store;
  bool _isImporting = false;

  bool get isImporting => _isImporting;

  Future<int> installOrUpdate({
    void Function(int importedEntries)? onProgress,
  }) async {
    if (_isImporting) {
      throw StateError('The dictionary is already being imported.');
    }
    _isImporting = true;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25);
    var imported = 0;
    var batch = <Map<String, Object?>>[];
    try {
      final language = LearningLanguage.current;
      final request = await client.getUrl(
        language.isJapanese ? sourceUri : packedUri(language.code),
      );
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'The dictionary download returned HTTP ${response.statusCode}.',
        );
      }

      await _store.beginDictionaryImport();
      final text = response.transform(gzip.decoder).transform(utf8.decoder);
      final entries = language.isJapanese
          ? text
                .toXmlEvents()
                .normalizeEvents()
                .selectSubtreeEvents((event) => event.name == 'entry')
                .toXmlNodes()
                .expand((nodes) => nodes)
                .map((node) => node is XmlElement ? _parseEntry(node) : null)
          : text
                .transform(const LineSplitter())
                .map((line) => packedEntry(line, imported));

      await for (final entry in entries) {
        if (entry == null) continue;
        batch.add(entry);
        imported++;
        if (batch.length >= 400) {
          await _store.addDictionaryBatch(batch);
          batch = <Map<String, Object?>>[];
          onProgress?.call(imported);
        }
      }
      if (batch.isNotEmpty) await _store.addDictionaryBatch(batch);
      if (imported == 0) {
        throw const FormatException(
          'The dictionary download contained no entries.',
        );
      }
      await _store.finishDictionaryImport(imported);
      onProgress?.call(imported);
      return imported;
    } catch (_) {
      await _store.cancelDictionaryImport();
      rethrow;
    } finally {
      client.close(force: true);
      _isImporting = false;
    }
  }

  static const Map<String, String> _accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };

  /// One line of a packed dictionary: `[word, reading, [[gloss], ...]]`.
  static Map<String, Object?>? packedEntry(String line, int number) {
    if (line.trim().isEmpty) return null;
    final [String word, String reading, List<dynamic> senses] =
        jsonDecode(line) as List<dynamic>;
    final terms = <String>{
      word.toLowerCase(),
      // Found without the accent keys, too.
      word.toLowerCase().replaceAllMapped(
        RegExp('[áéíóúüñ]'),
        (match) => _accents[match[0]]!,
      ),
      if (reading.isNotEmpty) reading.toLowerCase(),
    };
    for (final sense in senses) {
      for (final gloss in sense as List<dynamic>) {
        final words = '$gloss'
            .toLowerCase()
            .split(RegExp(r'[^\p{L}\p{N}-]+', unicode: true))
            .where((part) => part.length >= 2)
            .toList();
        // A long definition would put its entry under every word in it.
        if (words.length <= 4) terms.addAll(words);
      }
    }
    return {
      'id': '$number'.padLeft(7, '0'),
      'kanji': [word],
      'readings': [if (reading.isNotEmpty) reading],
      'senses': senses,
      'terms': terms.toList(),
    };
  }

  Map<String, Object?>? _parseEntry(XmlElement entry) {
    final id = entry.getElement('ent_seq')?.innerText.trim();
    if (id == null || id.isEmpty) return null;
    final kanji = entry
        .findElements('k_ele')
        .expand((element) => element.findElements('keb'))
        .map((element) => element.innerText.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    final readings = entry
        .findElements('r_ele')
        .expand((element) => element.findElements('reb'))
        .map((element) => element.innerText.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    final senses = entry
        .findElements('sense')
        .map(
          (sense) => sense
              .findElements('gloss')
              .map((gloss) => gloss.innerText.trim())
              .where((value) => value.isNotEmpty)
              .toList(),
        )
        .where((values) => values.isNotEmpty)
        .toList();
    final terms = <String>{};
    for (final value in [...kanji, ...readings]) {
      terms.add(value.toLowerCase());
    }
    for (final gloss in senses.expand((group) => group)) {
      final normalized = gloss
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (normalized.isNotEmpty) terms.add(normalized);
      for (final part in normalized.split(
        RegExp(r'[^\p{L}\p{N}-]+', unicode: true),
      )) {
        if (part.length >= 2) terms.add(part);
      }
    }
    return {
      'id': id,
      'kanji': kanji,
      'readings': readings,
      'senses': senses,
      'terms': terms.toList(),
    };
  }
}
