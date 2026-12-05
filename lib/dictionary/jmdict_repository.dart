import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../data/local_learning_store.dart';

class JmDictRepository {
  JmDictRepository(this._store);

  static final Uri sourceUri = Uri.parse(
    'https://www.edrdg.org/pub/Nihongo/JMdict_e_NG.gz',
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
      final request = await client.getUrl(sourceUri);
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'JMdict download returned HTTP ${response.statusCode}.',
        );
      }

      await _store.beginDictionaryImport();
      final entryNodes = response
          .transform(gzip.decoder)
          .transform(utf8.decoder)
          .toXmlEvents()
          .normalizeEvents()
          .selectSubtreeEvents((event) => event.name == 'entry')
          .toXmlNodes()
          .expand((nodes) => nodes);

      await for (final node in entryNodes) {
        if (node is! XmlElement) continue;
        final entry = _parseEntry(node);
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
          'The JMdict download contained no entries.',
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
