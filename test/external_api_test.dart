import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/ai/external_api.dart';
import 'package:tutor_app/ai/external_api_settings.dart';
import 'package:tutor_app/ai/local_model_runtime.dart';
import 'package:tutor_app/ai/model_options.dart';
import 'package:tutor_app/ai/model_router.dart';
import 'package:tutor_app/data/secret_store.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/external_api_form.dart';
import 'package:tutor_app/widgets/model_picker.dart';

/// A provider on this computer. [handle] decides the reply.
class _Server {
  _Server._(this._server);

  final HttpServer _server;
  final List<HttpRequest> requests = [];
  final List<String> bodies = [];
  late FutureOr<void> Function(HttpRequest request, String body) handle;

  static Future<_Server> start() async {
    final server = _Server._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    server._server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      server.requests.add(request);
      server.bodies.add(body);
      await server.handle(request, body);
    });
    return server;
  }

  Uri get url => Uri.parse('http://127.0.0.1:${_server.port}/v1');

  void json(HttpRequest request, Object body, [int status = 200]) =>
      request.response
        ..statusCode = status
        ..write(jsonEncode(body))
        ..close();

  void sse(HttpRequest request, List<Object> contents) {
    for (final content in contents) {
      request.response.write(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': content},
            },
          ],
        })}\n\n',
      );
    }
    request.response
      ..write('data: [DONE]\n\n')
      ..close();
  }

  Future<void> stop() => _server.close(force: true);
}

class _FakeSecrets implements SecretStore {
  final Map<String, String> values = {};
  bool broken = false;

  @override
  Future<String?> read(String name) async =>
      broken ? throw StateError('locked') : values[name];

  @override
  Future<void> write(String name, String value) async =>
      broken ? throw StateError('locked') : values[name] = value;

  @override
  Future<void> delete(String name) async => values.remove(name);
}

class _FakeClient extends ExternalApiClient {
  _FakeClient({required super.baseUrl, super.apiKey, required this.log});

  final List<String> log;

  @override
  Future<List<String>> listModels() async {
    log.add('$baseUrl|$apiKey');
    if (apiKey == 'wrong') throw ExternalApiException.rejected;
    return ['model-a', 'model-b'];
  }

  @override
  Stream<String> chat({
    required String model,
    required List<ExternalChatMessage> messages,
  }) {
    log.add(messages.map((m) => '${m.role}:${m.text}').join('|'));
    return Stream.fromIterable(['Hel', 'lo']);
  }
}

class _FakeLocal implements LocalModelRuntime {
  final List<String> calls = [];

  @override
  Future<void> loadModel(String modelId) async => calls.add('load $modelId');

  @override
  Future<void> unloadModel() async => calls.add('unload');

  @override
  Future<void> setSystemPrompt(String prompt, {bool tools = true}) async =>
      calls.add('prompt $prompt');

  @override
  Future<void> resetConversation() async => calls.add('reset');

  @override
  Stream<String> sendMessage(
    String prompt, {
    List<String> imagePaths = const [],
  }) {
    calls.add('send $prompt');
    return Stream.value('local');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('address', () {
    String? parse(String text) =>
        ExternalApiClient.parseBaseUrl(text)?.toString();

    test('is completed and cleaned up', () {
      expect(parse('api.example.com'), 'https://api.example.com/v1');
      expect(parse(' https://a.com/v1/ '), 'https://a.com/v1');
      expect(parse('https://a.com/v1/chat/completions'), 'https://a.com/v1');
      expect(parse('https://a.com/openai/models'), 'https://a.com/openai');
      expect(parse('192.168.1.5:11434'), 'http://192.168.1.5:11434/v1');
    });

    test('never sends a key unencrypted over the internet', () {
      expect(parse('http://api.example.com/v1'), isNull);
      expect(parse('http://8.8.8.8'), isNull);
      expect(parse('http://172.15.0.1'), isNull);
      expect(parse('http://172.16.0.1'), isNotNull);
      expect(parse('ftp://a.com'), isNull);
      expect(parse('https://user:pass@a.com'), isNull);
      expect(parse('two words'), isNull);
      expect(parse(''), isNull);
    });

    test('every named provider has a usable address', () {
      for (final provider in ExternalProvider.all.where((p) => !p.isCustom)) {
        expect(parse(provider.baseUrl!), provider.baseUrl);
      }
    });
  });

  group('client', () {
    late _Server server;
    late ExternalApiClient client;
    setUp(() async {
      // Widget tests block the network; this server is on this computer.
      HttpOverrides.global = null;
      server = await _Server.start();
      client = ExternalApiClient(baseUrl: server.url, apiKey: 'sk-test');
    });
    tearDown(() => server.stop());

    const question = [ExternalChatMessage('user', 'Hi')];

    test('lists only models that can chat', () async {
      server.handle = (request, _) => server.json(request, {
        'data': [
          {'id': 'zeta'},
          {'id': 'models/gemini-x'},
          {'id': 'Alpha'},
          {'id': 'text-embedding-3'},
          {'id': 'whisper-1'},
          {
            'id': 'mistral-fim',
            'capabilities': {'completion_chat': false},
          },
          {'id': 5},
        ],
      });
      expect(await client.listModels(), ['Alpha', 'gemini-x', 'zeta']);
      final request = server.requests.single;
      expect(request.uri.path, '/v1/models');
      expect(request.headers.value('authorization'), 'Bearer sk-test');
    });

    test('streams the answer without thoughts', () async {
      server.handle = (request, _) => server.sse(request, [
        '<thi',
        'nk>secret plan</th',
        'ink>\n\nこん',
        'にちは',
      ]);
      final parts = await client.chat(model: 'm', messages: question).toList();
      expect(parts.join(), 'こんにちは');
      final body = jsonDecode(server.bodies.single) as Map;
      expect(body['model'], 'm');
      expect(body['stream'], isTrue);
      expect(body['messages'], [
        {'role': 'user', 'content': 'Hi'},
      ]);
      // Several providers reject sampling settings of newer models.
      expect(body.keys, unorderedEquals(['model', 'stream', 'messages']));
    });

    test('reads typed parts and keeps a lone bracket', () async {
      server.handle = (request, _) => server.sse(request, [
        [
          {'type': 'thinking', 'thinking': []},
        ],
        [
          {'type': 'text', 'text': '<'},
        ],
        '3',
      ]);
      expect(
        (await client.chat(model: 'm', messages: question).toList()).join(),
        '<3',
      );
    });

    test('sends pictures as data', () async {
      final picture = File('${Directory.systemTemp.path}/tutor_api_test.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      addTearDown(() => picture.deleteSync());
      server.handle = (request, _) => server.sse(request, ['ok']);
      await client
          .chat(
            model: 'm',
            messages: [
              ExternalChatMessage('user', 'Hi', imagePaths: [picture.path]),
            ],
          )
          .drain<void>();
      expect(server.bodies.single, contains('data:image/jpeg;base64,AQID'));
    });

    test('explains problems without the key or the server reply', () async {
      for (final (status, expected) in [
        (401, ExternalApiException.rejected),
        (429, ExternalApiException.limited),
        (404, ExternalApiException.notFound),
        (302, ExternalApiException.notFound),
        (500, ExternalApiException.failed),
      ]) {
        server.handle = (request, _) =>
            server.json(request, {'error': 'bad key sk-test'}, status);
        await expectLater(
          client.chat(model: 'm', messages: question).drain<void>(),
          throwsA(expected),
        );
        expect('$expected', isNot(contains('sk-test')));
      }
      // Gemini reports a wrong key like this.
      server.handle = (request, _) => server.json(request, {}, 400);
      await expectLater(
        client.listModels(),
        throwsA(ExternalApiException.rejected),
      );
      server.handle = (request, _) => request.response
        ..write('<html>')
        ..close();
      await expectLater(
        client.listModels(),
        throwsA(ExternalApiException.notFound),
      );
      await server.stop();
      await expectLater(
        client.listModels(),
        throwsA(ExternalApiException.unreachable),
      );
    });

    test('stopping an answer closes the connection', () async {
      // A plain socket notices at once when the other side hangs up.
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(socket.close);
      final gone = Completer<void>();
      void hungUp() => gone.isCompleted ? null : gone.complete();
      socket.listen((connection) {
        connection.done.ignore();
        var answered = false;
        connection.listen(
          (_) {
            if (answered) return;
            answered = true;
            // The answer never ends by itself.
            connection.write(
              'HTTP/1.1 200 OK\r\ncontent-type: text/event-stream\r\n\r\n'
              'data: {"choices":[{"delta":{"content":"word"}}]}\n\n',
            );
          },
          onDone: hungUp,
          onError: (Object _) => hungUp(),
        );
      });
      final first = Completer<void>();
      final subscription = ExternalApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:${socket.port}/v1'),
      ).chat(model: 'm', messages: question).listen((_) => first.complete());
      await first.future;
      expect(gone.isCompleted, isFalse);
      await subscription.cancel();
      await gone.future.timeout(const Duration(seconds: 5));
    });
  });

  group('router', () {
    late _FakeLocal local;
    late List<String> log;
    late ModelRouter router;
    setUp(() {
      local = _FakeLocal();
      log = [];
      router = ModelRouter(
        local: local,
        client: (provider) => provider == 'openai'
            ? _FakeClient(baseUrl: Uri.parse('https://a.com/v1'), log: log)
            : null,
      );
    });

    test('ids keep provider and model apart', () {
      final id = externalModelId('custom', 'gemma4:e4b');
      expect(isExternalModel(id), isTrue);
      expect(isExternalModel('gemma-4-E4B-it'), isFalse);
      expect(parseExternalModel(id), (
        providerId: 'custom',
        model: 'gemma4:e4b',
      ));
    });

    test('an external chat remembers its conversation', () async {
      await router.setSystemPrompt('Be kind', tools: false);
      await router.loadModel('api:openai:gpt');
      expect(local.calls, ['prompt Be kind', 'unload']);
      expect(await router.sendMessage('One').join(), 'Hello');
      await router.sendMessage('Two').drain<void>();
      expect(log, [
        'system:Be kind|user:One',
        'system:Be kind|user:One|assistant:Hello|user:Two',
      ]);
      await router.resetConversation();
      await router.sendMessage('Three').drain<void>();
      expect(log.last, 'system:Be kind|user:Three');
      expect(local.calls, isNot(contains('reset')));
    });

    test('local models still run on the phone', () async {
      await router.loadModel('api:openai:gpt');
      await router.loadModel('gemma');
      expect(await router.sendMessage('Hi').join(), 'local');
      expect(log, isEmpty);
    });

    test('a removed provider gives a clear error', () async {
      await expectLater(
        router.loadModel('api:groq:x'),
        throwsA(isA<ExternalApiException>()),
      );
    });
  });

  group('settings', () {
    late _FakeSecrets secrets;
    late Map<String, String> stored;
    late List<String> log;
    ExternalApiSettings create() => ExternalApiSettings(
      secrets: secrets,
      saveSetting: (key, value) async => stored[key] = value,
      connect: ({required baseUrl, apiKey}) =>
          _FakeClient(baseUrl: baseUrl, apiKey: apiKey, log: log),
    );
    final openai = ExternalProvider.byId('openai');
    final groq = ExternalProvider.byId('groq');
    setUp(() {
      secrets = _FakeSecrets();
      stored = {};
      log = [];
    });

    test(
      'several providers survive a restart, keys stay out of settings',
      () async {
        final settings = create();
        await settings.setEnabled(true);
        expect(await settings.save(openai, key: ' sk-one '), isTrue);
        expect(await settings.save(groq, key: 'sk-two'), isTrue);
        expect(stored.values.join(), isNot(contains('sk-')));
        expect(secrets.values.values, ['sk-one', 'sk-two']);

        final again = create();
        await again.load(stored);
        expect(again.modelIds, [
          'api:openai:model-a',
          'api:openai:model-b',
          'api:groq:model-a',
          'api:groq:model-b',
        ]);
        expect(again.client('groq')!.apiKey, 'sk-two');
        expect(again.error, isNull);

        await again.remove(openai);
        expect(secrets.values.keys, ['api_key_groq']);
        expect(again.modelIds, hasLength(2));
        await again.setEnabled(false);
        expect(again.modelIds, isEmpty);
        expect(again.client('groq'), isNull);
      },
    );

    test('a rejected key is not saved and the old one stays', () async {
      final settings = create();
      await settings.save(openai, key: 'good');
      expect(await settings.save(openai, key: 'wrong'), isFalse);
      expect(settings.error, ExternalApiException.rejected.message);
      expect(secrets.values.values, ['good']);
      expect(settings.busy, isFalse);
    });

    test('a saved key never goes to another server', () async {
      final settings = create();
      const custom = ExternalProvider.custom;
      await settings.save(custom, url: 'https://one.com', key: 'k1');
      await settings.save(custom, url: 'https://one.com/other', key: '');
      await settings.save(custom, url: 'https://two.com', key: '');
      expect(log, [
        'https://one.com/v1|k1',
        'https://one.com/other|k1',
        'https://two.com/v1|null',
      ]);
      expect(secrets.values, isEmpty);
    });

    test('problems with the secure storage are reported', () async {
      final settings = create();
      secrets.broken = true;
      expect(await settings.save(openai, key: 'k'), isFalse);
      expect(settings.error, contains('securely'));
      expect(settings.modelIds, isEmpty);

      secrets.broken = false;
      await settings.save(openai, key: 'k');
      secrets.broken = true;
      final again = create();
      await again.load(stored);
      expect(again.error, contains('could not be read'));
    });

    test('damaged settings do no harm', () async {
      final settings = create();
      await settings.load({
        ExternalApiSettings.enabledKey: 'true',
        ExternalApiSettings.connectionsKey: '{"openai": [',
      });
      expect(settings.modelIds, isEmpty);
    });
  });

  test('favorites come first, in the order they were marked', () {
    final options = modelOptions(
      installed: {'gemma-4-E2B-it'},
      external: ['api:openai:a', 'api:groq:b'],
      favorites: ['api:groq:b', 'gone', 'gemma-4-E2B-it'],
    );
    expect(options.map((o) => o.id), [
      'api:groq:b',
      'gemma-4-E2B-it',
      'gemma-4-E4B-it',
      'LFM3-1.7B_mixed_int4_ekv4096',
      'Qwen3.5-4B_mixed_int4_fp16_gpu_composite_v0200',
      'Qwen3.5-2B_int8_fp16_gpu_composite_v0200',
      'LFM2.5-1.2B-JP_int8_v0200',
      'api:openai:a',
    ]);
    expect(options.map((o) => o.favorite).take(2), [true, true]);
    expect(options.where((o) => o.favorite), hasLength(2));
    expect(options.where((o) => o.available).map((o) => o.id), [
      'api:groq:b',
      'gemma-4-E2B-it',
      'api:openai:a',
    ]);
    expect(options.first.name, 'b');
    expect(options.first.provider, 'Groq');
  });

  Widget app(Widget child, {double textScale = 1}) => MaterialApp(
    theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(402, 860),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  testWidgets('holding a model marks it, tapping selects it', (tester) async {
    final held = <String>[];
    final tapped = <String>[];
    Widget picker(List<String> favorites, {int extra = 0}) {
      final models = modelOptions(
        installed: {'gemma-4-E4B-it'},
        external: [
          'api:openai:gpt',
          for (var i = 0; i < extra; i++) 'api:groq:llama-$i',
        ],
        favorites: favorites,
      );
      return app(
        SizedBox(
          height: ModelPicker.openHeight(models.length),
          child: ModelPicker(
            isOpen: true,
            selectedModel: 'gemma-4-E4B-it',
            models: models,
            onToggle: () {},
            onSelect: tapped.add,
            onDownload: (_) {},
            onToggleFavorite: held.add,
            downloadStates: const {},
          ),
        ),
      );
    }

    await tester.pumpWidget(picker([]));
    // The list shows six rows; the external model comes after the local ones.
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('gpt'));
    await tester.tap(find.text('gpt'));
    expect(held, ['api:openai:gpt']);
    expect(tapped, ['api:openai:gpt']);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    // Exactly one row is marked as the one in use.
    expect(find.text('On this device · Selected'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.pumpWidget(picker(['api:openai:gpt']));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('gpt')).dy,
      lessThan(tester.getTopLeft(find.text('Gemma 4 E4B')).dy),
    );

    await tester.pumpWidget(picker([], extra: 40));
    await tester.enterText(find.byType(TextField), 'llama-39');
    await tester.pump();
    expect(find.text('llama-39'), findsNWidgets(2));
    expect(find.text('gpt'), findsNothing);
  });

  testWidgets('the form saves a key and never shows it again', (tester) async {
    for (final scale in [1.0, 2.0]) {
      final settings = ExternalApiSettings(
        secrets: _FakeSecrets(),
        saveSetting: (_, _) async {},
        connect: ({required baseUrl, apiKey}) =>
            _FakeClient(baseUrl: baseUrl, apiKey: apiKey, log: []),
      );
      await tester.pumpWidget(
        app(
          Padding(
            padding: const EdgeInsets.all(20),
            child: ExternalApiForm(key: ValueKey(scale), settings: settings),
          ),
          textScale: scale,
        ),
      );
      await tester.tap(find.text('Mistral'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      await tester.enterText(field, 'wrong');
      await tester.ensureVisible(find.text('Save and load models'));
      await tester.tap(find.text('Save and load models'));
      await tester.pumpAndSettle();
      expect(find.text('The provider rejected the API key.'), findsOneWidget);

      await tester.enterText(field, 'right');
      await tester.ensureVisible(find.text('Save and load models'));
      await tester.tap(find.text('Save and load models'));
      await tester.pumpAndSettle();
      expect(find.text('2 models available'), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(settings.connection('mistral')!.apiKey, 'right');
      expect(tester.takeException(), isNull);
    }
  });
}
