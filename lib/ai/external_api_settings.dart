import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/secret_store.dart';
import 'external_api.dart';
import 'model_router.dart';

/// One provider the learner has set up.
class ExternalConnection {
  const ExternalConnection({
    required this.baseUrl,
    required this.models,
    this.apiKey,
  });

  final Uri baseUrl;
  final List<String> models;
  final String? apiKey;
}

/// The learner's external providers. Several can be set up side by side.
///
/// The keys only live in [SecretStore] and in memory. Addresses and model names
/// are stored in the app settings, so the models are listed offline too.
class ExternalApiSettings extends ChangeNotifier {
  ExternalApiSettings({
    required this.saveSetting,
    this.secrets = const SecretStore(),
    this.connect = ExternalApiClient.new,
  });

  final Future<void> Function(String key, String value) saveSetting;
  final SecretStore secrets;
  final ExternalApiClient Function({required Uri baseUrl, String? apiKey})
  connect;

  static const String enabledKey = 'external_api_enabled';
  static const String connectionsKey = 'external_api_connections';
  static const List<String> settingKeys = [enabledKey, connectionsKey];

  bool _enabled = false;
  final Map<String, ExternalConnection> _connections = {};
  bool _busy = false;
  String? _error;
  bool _disposed = false;

  bool get enabled => _enabled;
  bool get busy => _busy;

  /// English UI key of the last problem, or null.
  String? get error => _error;

  ExternalConnection? connection(String providerId) => _connections[providerId];

  /// Ids of all usable external models, in the order of the providers.
  List<String> get modelIds => [
    if (_enabled)
      for (final provider in ExternalProvider.all)
        for (final model in _connections[provider.id]?.models ?? const [])
          externalModelId(provider.id, model),
  ];

  ExternalApiClient? client(String providerId) {
    final connection = _connections[providerId];
    return _enabled && connection != null
        ? connect(baseUrl: connection.baseUrl, apiKey: connection.apiKey)
        : null;
  }

  static String _secretName(String providerId) => 'api_key_$providerId';

  Future<void> load(Map<String, String> settings) async {
    _enabled = settings[enabledKey] == 'true';
    Object? stored;
    try {
      stored = jsonDecode(settings[connectionsKey] ?? '{}');
    } on FormatException {
      stored = null;
    }
    if (stored is Map<String, dynamic>) {
      for (final provider in ExternalProvider.all) {
        final entry = stored[provider.id];
        if (entry is! Map<String, dynamic>) continue;
        final baseUrl = ExternalApiClient.parseBaseUrl(
          provider.baseUrl ?? '${entry['url'] ?? ''}',
        );
        final models = entry['models'];
        if (baseUrl == null || models is! List) continue;
        String? key;
        try {
          key = await secrets.read(_secretName(provider.id));
        } catch (_) {
          // Handled below like a key that can no longer be decrypted.
        }
        if (key == null && entry['has_key'] == true) {
          _error =
              'A saved API key could not be read. Please enter it again.';
        }
        _connections[provider.id] = ExternalConnection(
          baseUrl: baseUrl,
          apiKey: key,
          models: models.whereType<String>().toList(growable: false),
        );
      }
    }
    _notify();
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    _notify();
    await saveSetting(enabledKey, '$value');
  }

  /// Checks the key by loading the models, and only then saves everything.
  /// An empty [key] keeps the saved one, but only for the same server: a key
  /// must never be sent to a different one.
  Future<bool> save(
    ExternalProvider provider, {
    required String key,
    String url = '',
  }) async {
    if (_busy) return false;
    final baseUrl = ExternalApiClient.parseBaseUrl(provider.baseUrl ?? url);
    if (baseUrl == null) {
      return _fail(
        'Enter a valid address that starts with https://. Unencrypted addresses only work in your home network.',
      );
    }
    final old = _connections[provider.id];
    final typed = key.trim();
    final apiKey = typed.isNotEmpty
        ? typed
        : old?.baseUrl.origin == baseUrl.origin
        ? old?.apiKey
        : null;
    if (apiKey == null && !provider.isCustom) {
      return _fail('Enter your API key');
    }
    _busy = true;
    _error = null;
    _notify();
    try {
      final models = await connect(
        baseUrl: baseUrl,
        apiKey: apiKey,
      ).listModels();
      if (models.isEmpty) throw ExternalApiException.notFound;
      if (apiKey == null) {
        await secrets.delete(_secretName(provider.id));
      } else if (apiKey != old?.apiKey) {
        await secrets.write(_secretName(provider.id), apiKey);
      }
      _connections[provider.id] = ExternalConnection(
        baseUrl: baseUrl,
        apiKey: apiKey,
        models: models,
      );
      await _saveConnections();
      _busy = false;
      _notify();
      return true;
    } on ExternalApiException catch (error) {
      return _fail(error.message);
    } catch (_) {
      return _fail('The API key could not be saved securely on this device.');
    }
  }

  /// Forgets a provider and deletes its key.
  Future<void> remove(ExternalProvider provider) async {
    await secrets.delete(_secretName(provider.id));
    _connections.remove(provider.id);
    _error = null;
    _notify();
    await _saveConnections();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  /// Never contains a key, only whether there is one.
  Future<void> _saveConnections() => saveSetting(
    connectionsKey,
    jsonEncode({
      for (final MapEntry(key: id, value: connection) in _connections.entries)
        id: {
          'url': '${connection.baseUrl}',
          'has_key': connection.apiKey != null,
          'models': connection.models,
        },
    }),
  );

  bool _fail(String message) {
    _busy = false;
    _error = message;
    _notify();
    return false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
