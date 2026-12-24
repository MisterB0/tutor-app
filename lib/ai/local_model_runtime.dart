import 'package:flutter/services.dart';

/// Platform-neutral contract used by the app for all on-device model work.
///
/// The first implementation talks to the Android host through platform
/// channels. The UI should depend on this contract rather than LiteRT-LM or
/// any other inference engine directly.
abstract interface class LocalModelRuntime {
  Future<RuntimeInfo> getRuntimeInfo();

  Future<DeviceBenchmark> runMiniBenchmark();

  Future<List<InstalledModel>> getInstalledModels();

  Stream<ModelDownloadEvent> get downloadEvents;

  Future<void> downloadModel({
    required String modelId,
    required String modelName,
    required Uri modelUri,
    String? authorizationToken,
  });

  Future<void> cancelDownload(String modelId);

  Future<void> loadModel(String modelId);

  Future<void> unloadModel();

  Future<void> deleteModel(String modelId);

  /// Installs [prompt] on a new conversation. [tools] gives the model access to
  /// the dictionary and the learner profile.
  Future<void> setSystemPrompt(String prompt, {bool tools = true});

  Future<void> resetConversation();

  Future<String> generateTitle({
    required String prompt,
    required String response,
  });

  Stream<String> sendMessage(
    String prompt, {
    List<String> imagePaths = const [],
  });
}

class RuntimeInfo {
  const RuntimeInfo({
    required this.platform,
    required this.runtimeName,
    required this.ready,
    this.message,
  });

  final String platform;
  final String runtimeName;
  final bool ready;
  final String? message;

  factory RuntimeInfo.fromMap(Map<Object?, Object?> map) => RuntimeInfo(
    platform: map['platform'] as String? ?? 'unknown',
    runtimeName: map['runtimeName'] as String? ?? 'unconfigured',
    ready: map['ready'] as bool? ?? false,
    message: map['message'] as String?,
  );
}

class DeviceBenchmark {
  const DeviceBenchmark({
    required this.totalMemoryMb,
    required this.availableMemoryMb,
    required this.processorCount,
    required this.benchmarkMillis,
    required this.recommendedModelId,
  });

  final int totalMemoryMb;
  final int availableMemoryMb;
  final int processorCount;
  final int benchmarkMillis;
  final String recommendedModelId;

  factory DeviceBenchmark.fromMap(Map<Object?, Object?> map) => DeviceBenchmark(
    totalMemoryMb: map['totalMemoryMb'] as int? ?? 0,
    availableMemoryMb: map['availableMemoryMb'] as int? ?? 0,
    processorCount: map['processorCount'] as int? ?? 1,
    benchmarkMillis: map['benchmarkMillis'] as int? ?? 0,
    recommendedModelId:
        map['recommendedModelId'] as String? ?? 'gemma-4-E2B-it',
  );
}

class InstalledModel {
  const InstalledModel({required this.id, required this.path, this.sizeBytes});

  final String id;
  final String path;
  final int? sizeBytes;

  factory InstalledModel.fromMap(Map<Object?, Object?> map) => InstalledModel(
    id: map['id'] as String,
    path: map['path'] as String,
    sizeBytes: map['sizeBytes'] as int?,
  );
}

enum ModelDownloadStatus { started, progress, completed, failed, cancelled }

class ModelDownloadEvent {
  const ModelDownloadEvent({
    required this.modelId,
    required this.status,
    this.bytesDownloaded = 0,
    this.totalBytes,
    this.bytesPerSecond = 0,
    this.message,
  });

  final String modelId;
  final ModelDownloadStatus status;
  final int bytesDownloaded;
  final int? totalBytes;
  final int bytesPerSecond;
  final String? message;

  factory ModelDownloadEvent.fromMap(Map<Object?, Object?> map) {
    final statusName = map['status'] as String? ?? 'failed';
    return ModelDownloadEvent(
      modelId: map['modelId'] as String? ?? '',
      status: ModelDownloadStatus.values.firstWhere(
        (value) => value.name == statusName,
        orElse: () => ModelDownloadStatus.failed,
      ),
      bytesDownloaded: map['bytesDownloaded'] as int? ?? 0,
      totalBytes: map['totalBytes'] as int?,
      bytesPerSecond: map['bytesPerSecond'] as int? ?? 0,
      message: map['message'] as String?,
    );
  }
}

/// Method/event channel boundary for the Android-local runtime.
///
/// Android implements downloads and inference with the LiteRT-LM engine.
class AndroidLocalModelRuntime implements LocalModelRuntime {
  AndroidLocalModelRuntime();

  static const _methods = MethodChannel('app.tutor/local_models');
  static const _downloadEvents = EventChannel(
    'app.tutor/local_models/download_events',
  );
  static const _generationEvents = EventChannel(
    'app.tutor/local_models/generation_events',
  );

  @override
  Stream<ModelDownloadEvent> get downloadEvents =>
      _downloadEvents.receiveBroadcastStream().map(
        (event) => ModelDownloadEvent.fromMap(
          Map<Object?, Object?>.from(event as Map),
        ),
      );

  @override
  Future<RuntimeInfo> getRuntimeInfo() async {
    final result = await _methods.invokeMapMethod<Object?, Object?>(
      'getRuntimeInfo',
    );
    return RuntimeInfo.fromMap(result ?? const {});
  }

  @override
  Future<DeviceBenchmark> runMiniBenchmark() async {
    final result = await _methods.invokeMapMethod<Object?, Object?>(
      'runMiniBenchmark',
    );
    return DeviceBenchmark.fromMap(result ?? const {});
  }

  @override
  Future<List<InstalledModel>> getInstalledModels() async {
    final result = await _methods.invokeListMethod<Object?>(
      'getInstalledModels',
    );
    return (result ?? const [])
        .map(
          (item) =>
              InstalledModel.fromMap(Map<Object?, Object?>.from(item as Map)),
        )
        .toList(growable: false);
  }

  @override
  Future<void> downloadModel({
    required String modelId,
    required String modelName,
    required Uri modelUri,
    String? authorizationToken,
  }) => _methods.invokeMethod<void>('downloadModel', {
    'modelId': modelId,
    'modelName': modelName,
    'modelUri': modelUri.toString(),
    'authorizationToken': ?authorizationToken,
  });

  @override
  Future<void> cancelDownload(String modelId) =>
      _methods.invokeMethod<void>('cancelDownload', {'modelId': modelId});

  @override
  Future<void> loadModel(String modelId) =>
      _methods.invokeMethod<void>('loadModel', {'modelId': modelId});

  @override
  Future<void> unloadModel() => _methods.invokeMethod<void>('unloadModel');

  @override
  Future<void> deleteModel(String modelId) =>
      _methods.invokeMethod<void>('deleteModel', {'modelId': modelId});

  @override
  Future<void> setSystemPrompt(String prompt, {bool tools = true}) =>
      _methods.invokeMethod<void>('setSystemPrompt', {
        'prompt': prompt,
        'tools': tools,
      });

  @override
  Future<void> resetConversation() =>
      _methods.invokeMethod<void>('resetConversation');

  @override
  Future<String> generateTitle({
    required String prompt,
    required String response,
  }) async =>
      await _methods.invokeMethod<String>('generateTitle', {
        'prompt': prompt,
        'response': response,
      }) ??
      'New Chat';

  @override
  Stream<String> sendMessage(
    String prompt, {
    List<String> imagePaths = const [],
  }) => _generationEvents
      .receiveBroadcastStream({
        'prompt': prompt,
        if (imagePaths.isNotEmpty) 'imagePaths': imagePaths,
      })
      .map((event) => event as String);
}

typedef TutorRuntime = AndroidLocalModelRuntime;
