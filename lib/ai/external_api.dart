import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A problem with the external provider. [message] is an English UI key and
/// never contains the key or the reply of the server.
class ExternalApiException implements Exception {
  const ExternalApiException(this.message);

  final String message;

  static const unreachable = ExternalApiException(
    'The provider could not be reached. Check the address and your connection.',
  );
  static const rejected = ExternalApiException(
    'The provider rejected the API key.',
  );
  static const notFound = ExternalApiException(
    'No compatible API was found at this address.',
  );
  static const limited = ExternalApiException(
    'The provider’s limit is reached or the account has no credit.',
  );
  static const failed = ExternalApiException(
    'The provider could not answer this request.',
  );

  @override
  String toString() => message;
}

class ExternalChatMessage {
  const ExternalChatMessage(this.role, this.text, {this.imagePaths = const []});

  /// `system`, `user` or `assistant`.
  final String role;
  final String text;
  final List<String> imagePaths;
}

/// A provider the learner can pick by name. All of them offer the OpenAI chat
/// format; the few differences are handled in [ExternalApiClient].
class ExternalProvider {
  const ExternalProvider(this.id, this.name, [this.baseUrl]);

  final String id;
  final String name;

  /// Null for [custom], where the learner enters the address.
  final String? baseUrl;

  bool get isCustom => baseUrl == null;

  static const custom = ExternalProvider('custom', 'Custom address');

  static const all = [
    ExternalProvider('openai', 'OpenAI', 'https://api.openai.com/v1'),
    ExternalProvider('anthropic', 'Anthropic', 'https://api.anthropic.com/v1'),
    ExternalProvider(
      'gemini',
      'Google Gemini',
      'https://generativelanguage.googleapis.com/v1beta/openai',
    ),
    ExternalProvider(
      'openrouter',
      'OpenRouter',
      'https://openrouter.ai/api/v1',
    ),
    ExternalProvider('mistral', 'Mistral', 'https://api.mistral.ai/v1'),
    ExternalProvider('groq', 'Groq', 'https://api.groq.com/openai/v1'),
    ExternalProvider('deepseek', 'DeepSeek', 'https://api.deepseek.com/v1'),
    custom,
  ];

  static ExternalProvider byId(String id) =>
      all.firstWhere((provider) => provider.id == id, orElse: () => custom);
}

/// Talks to a provider in the OpenAI format: `GET /models` and streaming
/// `POST /chat/completions`.
class ExternalApiClient {
  const ExternalApiClient({required this.baseUrl, this.apiKey});

  final Uri baseUrl;

  /// Null for servers without a key, such as one on the home network.
  final String? apiKey;

  static const Duration _connectTimeout = Duration(seconds: 15);

  /// Longest wait for the next piece of a reply. Large models think a while.
  static const Duration _silenceTimeout = Duration(seconds: 120);

  /// Turns what the learner typed into a base address, or null when it cannot
  /// be used. A plain host gets `/v1`. Unencrypted addresses are only accepted
  /// inside the home network, because the key and the chats would be readable.
  static Uri? parseBaseUrl(String input) {
    var text = input.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
    if (!text.contains('://')) {
      final host = Uri.tryParse('https://$text')?.host ?? '';
      text = '${_isLocal(host) ? 'http' : 'https'}://$text';
    }
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && _isLocal(uri.host))) {
      return null;
    }
    var path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    for (final suffix in const ['/chat/completions', '/models']) {
      if (path.endsWith(suffix)) {
        path = path.substring(0, path.length - suffix.length);
      }
    }
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path.isEmpty ? '/v1' : path,
    );
  }

  static bool _isLocal(String host) {
    if (host == 'localhost' || host.endsWith('.local')) return true;
    final address = InternetAddress.tryParse(host);
    if (address == null) return false;
    if (address.isLoopback || address.isLinkLocal) return true;
    final bytes = address.rawAddress;
    if (bytes.length != 4) return bytes.first & 0xfe == 0xfc;
    return bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] < 32) ||
        (bytes[0] == 192 && bytes[1] == 168);
  }

  /// Names of the provider's chat models, sorted.
  Future<List<String>> listModels() async {
    final client = _newClient();
    try {
      if (baseUrl.host == 'openrouter.ai') {
        // Its model list is public, so it says nothing about the key.
        await (await _send(client, 'GET', 'key')).drain<void>();
      }
      final response = await _send(
        client,
        'GET',
        _isAnthropic ? 'models?limit=1000' : 'models',
      );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(_connectTimeout);
      final decoded = jsonDecode(body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! List) throw ExternalApiException.notFound;
      final names = {
        for (final model in data.whereType<Map<String, dynamic>>())
          if (model['id'] case final String id
              when id.trim().isNotEmpty &&
                  !_notForChat.hasMatch(id) &&
                  !_cannotChat(model))
            // Gemini lists "models/name" but documents "name" for the chat.
            id.trim().replaceFirst(RegExp(r'^models/'), ''),
      }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return names;
    } catch (error) {
      throw _friendly(error);
    } finally {
      client.close(force: true);
    }
  }

  /// Providers list every model they have, also those that cannot chat.
  static final RegExp _notForChat = RegExp(
    r'embed|whisper|tts|dall-e|moderation|rerank|transcri|realtime|image|sora|'
    r'babbage|davinci|imagen|veo-|ocr',
    caseSensitive: false,
  );

  /// Mistral says for each model what it can do.
  static bool _cannotChat(Map<String, dynamic> model) {
    final capabilities = model['capabilities'];
    return capabilities is Map && capabilities['completion_chat'] == false;
  }

  bool get _isAnthropic => baseUrl.host == 'api.anthropic.com';

  /// Streams the reply piece by piece. Cancelling closes the connection, so the
  /// provider stops as well.
  Stream<String> chat({
    required String model,
    required List<ExternalChatMessage> messages,
  }) {
    final client = _newClient();
    final thoughts = _ThoughtFilter();
    var closed = false;
    late final StreamController<String> controller;

    Future<void> run() async {
      try {
        final response = await _send(client, 'POST', 'chat/completions', {
          'model': model,
          'stream': true,
          'messages': [for (final message in messages) await _encode(message)],
        });
        final lines = response
            .timeout(_silenceTimeout)
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter());
        await for (final line in lines) {
          if (closed) return;
          if (!line.startsWith('data:')) continue;
          final data = line.substring(5).trim();
          if (data == '[DONE]') break;
          final text = thoughts.add(_delta(data));
          if (text.isNotEmpty) controller.add(text);
        }
        final rest = thoughts.finish();
        if (rest.isNotEmpty && !closed) controller.add(rest);
      } catch (error) {
        if (!closed) controller.addError(_friendly(error));
      } finally {
        client.close(force: true);
        if (!closed) unawaited(controller.close());
      }
    }

    controller = StreamController<String>(
      onListen: () => unawaited(run()),
      onCancel: () {
        closed = true;
        client.close(force: true);
      },
    );
    return controller.stream;
  }

  static String _delta(String data) {
    final decoded = jsonDecode(data);
    if (decoded is! Map) return '';
    if (decoded['error'] != null) throw ExternalApiException.failed;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return '';
    final choice = choices.first;
    final delta = choice is Map ? choice['delta'] : null;
    final content = delta is Map ? delta['content'] : null;
    // Mistral sends a list of typed parts while a model is reasoning.
    return switch (content) {
      final String text => text,
      final List<dynamic> parts => [
        for (final part in parts.whereType<Map<String, dynamic>>())
          if (part['type'] == 'text' && part['text'] is String) part['text'],
      ].join(),
      _ => '',
    };
  }

  static Future<Map<String, Object?>> _encode(ExternalChatMessage message) async {
    if (message.imagePaths.isEmpty) {
      return {'role': message.role, 'content': message.text};
    }
    return {
      'role': message.role,
      'content': [
        {'type': 'text', 'text': message.text},
        for (final path in message.imagePaths)
          {
            'type': 'image_url',
            'image_url': {
              'url':
                  'data:image/jpeg;base64,'
                  '${base64Encode(await File(path).readAsBytes())}',
            },
          },
      ],
    };
  }

  HttpClient _newClient() => HttpClient()..connectionTimeout = _connectTimeout;

  Future<HttpClientResponse> _send(
    HttpClient client,
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final request = await client
        .openUrl(method, Uri.parse('$baseUrl/$path'))
        .timeout(_connectTimeout);
    // A redirect could carry the key to another server.
    request.followRedirects = false;
    final key = apiKey;
    if (key != null && key.isNotEmpty) {
      if (_isAnthropic && method == 'GET') {
        // Only its chat understands the OpenAI way to send a key.
        request.headers
          ..set('x-api-key', key)
          ..set('anthropic-version', '2023-06-01');
      } else {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      }
    }
    if (body != null) {
      request.headers.contentType = ContentType('application', 'json');
      request.add(utf8.encode(jsonEncode(body)));
    }
    final response = await request.close().timeout(_silenceTimeout);
    if (response.statusCode == 200) return response;
    throw switch (response.statusCode) {
      401 || 403 => ExternalApiException.rejected,
      // Gemini answers a wrong key with 400. These requests have no content
      // that could be wrong instead.
      400 when method == 'GET' => ExternalApiException.rejected,
      402 || 429 => ExternalApiException.limited,
      404 || 405 || >= 300 && < 400 => ExternalApiException.notFound,
      _ => ExternalApiException.failed,
    };
  }

  static ExternalApiException _friendly(Object error) => switch (error) {
    ExternalApiException() => error,
    FormatException() => ExternalApiException.notFound,
    ArgumentError() => ExternalApiException.rejected,
    _ => ExternalApiException.unreachable,
  };
}

/// Removes a `<think>…</think>` block that some open models write in front of
/// their answer.
class _ThoughtFilter {
  static const _start = '<think>';
  static const _end = '</think>';

  String _held = '';
  bool _thinking = false;
  bool _done = false;

  String add(String text) {
    if (_done) return text;
    _held += text;
    if (!_thinking) {
      final trimmed = _held.trimLeft();
      if (trimmed.startsWith(_start)) {
        _thinking = true;
      } else if (_start.startsWith(trimmed)) {
        return '';
      } else {
        return _release(_held);
      }
    }
    final end = _held.indexOf(_end);
    if (end < 0) return '';
    return _release(_held.substring(end + _end.length).trimLeft());
  }

  /// Text that was held back because it could have become a tag.
  String finish() => _done || _thinking ? '' : _release(_held);

  String _release(String text) {
    _done = true;
    _held = '';
    return text;
  }
}
