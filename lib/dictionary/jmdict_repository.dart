import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../data/local_learning_store.dart';
import '../study/learning_language.dart';

typedef _DictionarySource = ({Uri uri, bool japanese});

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
    var imported = 0;
    try {
      final language = LearningLanguage.current;
      await for (final batch in _batches((
        uri: language.isJapanese ? sourceUri : packedUri(language.code),
        japanese: language.isJapanese,
      ))) {
        // Only now, so a failed download leaves the old dictionary alone.
        if (imported == 0) await _store.beginDictionaryImport();
        await _store.addDictionaryBatch(batch);
        imported += batch.length;
        onProgress?.call(imported);
      }
      if (imported == 0) {
        throw const FormatException(
          'The dictionary download contained no entries.',
        );
      }
      await _store.finishDictionaryImport(imported);
      return imported;
    } catch (_) {
      await _store.cancelDictionaryImport();
      rethrow;
    } finally {
      _isImporting = false;
    }
  }

  /// Entries per write. Small, so the writes in between stay unnoticed.
  static const int _batchSize = 100;

  /// Downloads and reads the dictionary in an isolate of its own: the XML has
  /// over 200,000 entries, which would make the app stutter for a minute. The
  /// isolate waits until a batch is stored before it sends the next one.
  static Stream<List<Map<String, Object?>>> _batches(
    _DictionarySource source,
  ) async* {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(
      _readDictionary,
      (source, port.sendPort),
      onExit: port.sendPort,
    );
    SendPort? next;
    try {
      await for (final message in port) {
        switch (message) {
          case final SendPort ready:
            next = ready;
          case final List<Map<String, Object?>> batch:
            yield batch;
            next!.send(null);
          case (final Object error,):
            throw error;
          case null: // the isolate is done
            return;
        }
      }
    } finally {
      port.close();
      isolate.kill(priority: Isolate.immediate);
    }
  }

  static Future<void> _readDictionary(
    (_DictionarySource, SendPort) arguments,
  ) async {
    final (source, output) = arguments;
    final stored = ReceivePort();
    output.send(stored.sendPort);
    final turns = StreamIterator(stored);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25);
    try {
      final request = await client.getUrl(source.uri);
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'The dictionary download returned HTTP ${response.statusCode}.',
        );
      }
      var batch = <Map<String, Object?>>[];
      await for (final entry in readEntries(
        response,
        japanese: source.japanese,
      )) {
        batch.add(entry);
        if (batch.length < _batchSize) continue;
        output.send(batch);
        batch = [];
        await turns.moveNext();
      }
      if (batch.isNotEmpty) {
        output.send(batch);
        await turns.moveNext();
      }
    } on IOException catch (error) {
      output.send((HttpException('$error'),));
    } catch (error) {
      output.send((FormatException('$error'),));
    } finally {
      client.close(force: true);
      stored.close();
    }
  }

  /// The entries of a gzipped dictionary, JMdict's XML or a packed one.
  static Stream<Map<String, Object?>> readEntries(
    Stream<List<int>> data, {
    required bool japanese,
  }) async* {
    final text = data.transform(gzip.decoder).transform(utf8.decoder);
    if (japanese) {
      final nodes = text
          .toXmlEvents()
          .normalizeEvents()
          .selectSubtreeEvents((event) => event.name == 'entry')
          .toXmlNodes()
          .expand((nodes) => nodes);
      await for (final node in nodes) {
        if (node is! XmlElement) continue;
        if (_parseEntry(node) case final entry?) yield entry;
      }
      return;
    }
    var number = 0;
    await for (final line in text.transform(const LineSplitter())) {
      if (packedEntry(line, number) case final entry?) {
        number++;
        yield entry;
      }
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

  static Map<String, Object?>? _parseEntry(XmlElement entry) {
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
