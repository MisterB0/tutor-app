import 'dart:async';

import '../study/learning_language.dart';
import 'external_api.dart';
import 'local_model_runtime.dart';

/// Marks the ids of models that run at the external provider.
const String externalModelPrefix = 'api:';

bool isExternalModel(String? id) => id?.startsWith(externalModelPrefix) ?? false;

String externalModelId(String providerId, String model) =>
    '$externalModelPrefix$providerId:$model';

/// Provider and the provider's own model name behind an external id. The name
/// may contain colons itself.
({String providerId, String model}) parseExternalModel(String id) {
  final rest = id.substring(externalModelPrefix.length);
  final colon = rest.indexOf(':');
  return colon < 0
      ? (providerId: '', model: rest)
      : (providerId: rest.substring(0, colon), model: rest.substring(colon + 1));
}

/// Sends model work to the phone or to the external provider, depending on the
/// loaded model. The rest of the app uses one runtime and does not have to
/// know where a model runs.
class ModelRouter implements LocalModelRuntime {
  ModelRouter({required this.local, required this.client});

  final LocalModelRuntime local;

  /// The client for a provider id, or null when it is not set up or external
  /// models are off.
  final ExternalApiClient? Function(String providerId) client;

  /// Id of the external model in use, or null while a local one is.
  String? _external;
  String _systemPrompt = '';
  bool _tools = true;
  final List<ExternalChatMessage> _history = [];

  /// The local model gets dictionary and profile tools that a provider cannot
  /// call, although the default prompt mentions them.
  static const String _noToolsNote =
      '\n\nThe tools mentioned above are not available in this conversation. '
      'Answer from your own knowledge and never write tool calls.';

  @override
  Future<void> loadModel(String modelId) async {
    if (!isExternalModel(modelId)) {
      await local.loadModel(modelId);
      _external = null;
      _history.clear();
      return;
    }
    if (_clientFor(modelId) == null) throw ExternalApiException.unreachable;
    // Frees several gigabytes of memory.
    if (_external == null) await local.unloadModel();
    _external = modelId;
    _history.clear();
  }

  ExternalApiClient? _clientFor(String modelId) =>
      client(parseExternalModel(modelId).providerId);

  @override
  Future<void> setSystemPrompt(String prompt, {bool tools = true}) async {
    // The phone keeps the prompt too, for a later switch to a local model.
    await local.setSystemPrompt(prompt, tools: tools);
    _systemPrompt = prompt;
    _tools = tools;
    _history.clear();
  }

  @override
  Future<void> resetConversation() async {
    _history.clear();
    if (_external == null) await local.resetConversation();
  }

  @override
  Stream<String> sendMessage(
    String prompt, {
    List<String> imagePaths = const [],
  }) {
    final id = _external;
    if (id == null) return local.sendMessage(prompt, imagePaths: imagePaths);
    final model = parseExternalModel(id).model;
    final api = _clientFor(id);
    if (api == null) return Stream.error(ExternalApiException.unreachable);

    final question = ExternalChatMessage('user', prompt, imagePaths: imagePaths);
    final reply = StringBuffer();
    StreamSubscription<String>? subscription;
    late final StreamController<String> controller;
    // A stopped answer stays part of the conversation, a failed one does not.
    void remember() {
      if (reply.isEmpty) return;
      _history
        ..add(question)
        ..add(ExternalChatMessage('assistant', '$reply'));
      reply.clear();
    }

    controller = StreamController<String>(
      onListen: () => subscription = api
          .chat(
            model: model,
            messages: [
              if (_systemPrompt.isNotEmpty)
                ExternalChatMessage(
                  'system',
                  _tools ? '$_systemPrompt$_noToolsNote' : _systemPrompt,
                ),
              ..._history,
              question,
            ],
          )
          .listen(
            (text) {
              reply.write(text);
              controller.add(text);
            },
            onError: controller.addError,
            onDone: () {
              remember();
              unawaited(controller.close());
            },
          ),
      onCancel: () {
        remember();
        return subscription?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<String> generateTitle({
    required String prompt,
    required String response,
  }) async {
    final id = _external;
    final api = id == null ? null : _clientFor(id);
    if (id == null || api == null) {
      return local.generateTitle(prompt: prompt, response: response);
    }
    String short(String text) =>
        text.length <= 800 ? text : text.substring(0, 800);
    final title = await api
        .chat(
          model: parseExternalModel(id).model,
          messages: [
            ExternalChatMessage(
              'system',
              'Create a clear, concise title for a ${LearningLanguage.current.englishName} learning chat. '
                  'Write it in the language of the learner\'s question. '
                  'Return only 3 to 6 words, with no quotation marks or '
                  'punctuation.',
            ),
            ExternalChatMessage(
              'user',
              'First question: ${short(prompt)}\nAnswer: ${short(response)}',
            ),
          ],
        )
        .join();
    final line = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length <= 48 ? line : line.substring(0, 48).trim();
  }

  @override
  Stream<ModelDownloadEvent> get downloadEvents => local.downloadEvents;

  @override
  Future<RuntimeInfo> getRuntimeInfo() => local.getRuntimeInfo();

  @override
  Future<DeviceBenchmark> runMiniBenchmark() => local.runMiniBenchmark();

  @override
  Future<List<InstalledModel>> getInstalledModels() =>
      local.getInstalledModels();

  @override
  Future<void> downloadModel({
    required String modelId,
    required String modelName,
    required Uri modelUri,
    String? authorizationToken,
  }) => local.downloadModel(
    modelId: modelId,
    modelName: modelName,
    modelUri: modelUri,
    authorizationToken: authorizationToken,
  );

  @override
  Future<void> cancelDownload(String modelId) => local.cancelDownload(modelId);

  @override
  Future<void> unloadModel() => local.unloadModel();

  @override
  Future<void> deleteModel(String modelId) => local.deleteModel(modelId);
}
