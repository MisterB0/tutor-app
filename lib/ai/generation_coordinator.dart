import 'dart:async';

import 'local_model_runtime.dart';

/// Sends one prompt in a background session and returns the full reply.
/// [onText] gets the whole text so far whenever more arrives.
typedef AskModel =
    Future<String> Function(
      String prompt, {
      void Function(String text)? onText,
    });

/// Thrown inside a background session when the chat needs the model.
class GenerationInterrupted implements Exception {
  const GenerationInterrupted();

  @override
  String toString() => 'GenerationInterrupted';
}

/// Decides who may use the on-device model.
///
/// The runtime has a single conversation, which belongs to the chat. A
/// background session borrows it: it installs its own system prompt, and
/// afterwards the chat prompt is put back on a fresh conversation. The chat is
/// told through [onChatContextLost] that it has to replay its transcript with
/// the next message. The chat always wins: [yieldToChat] stops a session and
/// returns once the chat can use the model again.
class GenerationCoordinator {
  GenerationCoordinator({
    required this.runtime,
    required this.buildChatPrompt,
    required this.ensureModelLoaded,
    required this.chatModelId,
    required this.isChatBusy,
    required this.onChatContextLost,
    this.replyTimeout = const Duration(minutes: 5),
  });

  final LocalModelRuntime runtime;

  /// Builds the current chat system prompt. Null while storage is not open.
  final Future<String?> Function() buildChatPrompt;

  /// Loads a model through the app's own queue; a loaded model is a no-op.
  final Future<void> Function(String modelId) ensureModelLoaded;

  /// The model that is loaded for the chat. Read when a session starts and
  /// loaded again when the session used another one.
  final String? Function() chatModelId;

  /// True while the chat generates an answer or a title.
  final bool Function() isChatBusy;

  /// Called whenever the native conversation was replaced by an empty one.
  final void Function() onChatContextLost;

  final Duration replyTimeout;

  /// A reply longer than this is a model stuck in a loop.
  static const int maxReplyLength = 12000;

  _Session? _session;
  Future<void> _promptWork = Future<void>.value();
  String? _chatPrompt;
  bool _syncPending = false;
  bool _restorePending = false;
  int _chatHolds = 0;
  String? _chatModel;

  /// True from the start of a background session until the chat prompt is back.
  bool get isBackgroundActive => _session != null;

  /// Whether a background session may start right now.
  bool get canStart =>
      _session == null &&
      _chatHolds == 0 &&
      _chatPrompt != null &&
      !isChatBusy();

  /// Brings the native system prompt up to date with the learner's progress.
  ///
  /// Replacing the prompt also replaces the conversation, so nothing happens
  /// when the prompt did not change, and a change waits while an answer is
  /// being written. A running session installs the newest prompt when it ends.
  Future<void> syncChatPrompt() {
    if (_session != null) return Future<void>.value();
    final work = _promptWork.then((_) async {
      if (_deferSync()) return;
      final prompt = await buildChatPrompt();
      if (prompt == null || prompt == _chatPrompt || _deferSync()) return;
      await _installChatPrompt(prompt);
    });
    _promptWork = work.catchError((Object _) {});
    return work;
  }

  /// The very first prompt never waits: no conversation exists before it.
  bool _deferSync() {
    if (_chatPrompt == null || !isChatBusy()) return false;
    return _syncPending = true;
  }

  /// The chat finished an answer or a title: catch up on a delayed sync.
  Future<void> chatIdle() async {
    if (!_syncPending || isChatBusy()) return;
    _syncPending = false;
    await syncChatPrompt();
  }

  /// Installs [prompt] for the chat and reports a rejected prompt as an error.
  Future<void> applyChatPrompt(String prompt) =>
      runForChat(() => _installChatPrompt(prompt));

  /// Gives the chat a new, empty conversation.
  Future<void> resetChat() => runForChat(runtime.resetConversation);

  /// Runs [action] on the model with every background session out of the way.
  Future<T> runForChat<T>(Future<T> Function() action) async {
    _chatHolds++;
    try {
      await yieldToChat();
      return await action();
    } finally {
      _chatHolds--;
    }
  }

  /// Completes when no prompt update is on its way to the model.
  Future<void> promptSettled() => _promptWork;

  /// Stops a background session and waits until the chat owns the model again.
  Future<void> yieldToChat() async {
    final session = _session;
    if (session != null) {
      session.interrupt();
      await session.finished.future;
    }
    await _promptWork;
    if (_restorePending) await _restoreChat();
  }

  /// Runs [body] with a private system prompt and without the chat's tools.
  ///
  /// Throws [GenerationInterrupted] when the chat needs the model, before the
  /// start or in the middle of a reply.
  Future<T> runInBackground<T>({
    required String modelId,
    required String systemPrompt,
    required Future<T> Function(AskModel ask) body,
  }) async {
    if (!canStart) throw const GenerationInterrupted();
    final session = _session = _Session();
    var borrowed = false;
    try {
      await _promptWork;
      session.check();
      _chatModel = chatModelId();
      borrowed = true;
      await ensureModelLoaded(modelId);
      session.check();
      await runtime.setSystemPrompt(systemPrompt, tools: false);
      session.check();
      final result = await body(
        (prompt, {onText}) => _ask(session, prompt, onText),
      );
      session.check();
      return result;
    } finally {
      session.stopListening();
      if (borrowed) await _restoreChat();
      _session = null;
      session.finished.complete();
    }
  }

  Future<String> _ask(
    _Session session,
    String prompt,
    void Function(String text)? onText,
  ) async {
    session.check();
    final reply = StringBuffer();
    final done = session.reply = Completer<void>();
    session.subscription = runtime
        .sendMessage(prompt)
        .listen(
          (chunk) {
            reply.write(chunk);
            onText?.call(reply.toString());
            if (reply.length > maxReplyLength && !done.isCompleted) {
              done.complete();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!done.isCompleted) done.completeError(error, stackTrace);
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    try {
      await done.future.timeout(replyTimeout);
    } finally {
      session.stopListening();
    }
    return reply.toString();
  }

  Future<void> _installChatPrompt(String prompt) async {
    await runtime.setSystemPrompt(prompt);
    _chatPrompt = prompt;
    _restorePending = false;
    onChatContextLost();
  }

  /// Puts the chat's model and prompt back. Never throws: a failure is retried
  /// before the next chat message.
  Future<void> _restoreChat() async {
    _restorePending = true;
    final model = _chatModel;
    if (model != null) {
      try {
        await ensureModelLoaded(model);
      } catch (_) {
        // The chat reports a missing model itself.
      }
    }
    String? fresh;
    try {
      fresh = await buildChatPrompt();
    } catch (_) {
      // Fall back to the last prompt that worked.
    }
    for (final prompt in {?fresh, ?_chatPrompt}) {
      try {
        await _installChatPrompt(prompt);
        return;
      } catch (_) {
        // Try the next candidate.
      }
    }
    onChatContextLost();
  }
}

/// One background use of the model.
class _Session {
  final Completer<void> finished = Completer<void>();
  StreamSubscription<String>? subscription;
  Completer<void>? reply;
  bool _interrupted = false;

  void check() {
    if (_interrupted) throw const GenerationInterrupted();
  }

  void interrupt() {
    _interrupted = true;
    stopListening();
    final pending = reply;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(const GenerationInterrupted());
    }
  }

  /// Cancelling the stream also cancels the native generation.
  void stopListening() {
    unawaited(subscription?.cancel());
    subscription = null;
  }
}
