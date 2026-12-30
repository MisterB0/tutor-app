import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'widgets/side_panel.dart';
import 'widgets/learning_language_sheet.dart';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai/ai_json.dart';
import 'ai/external_api.dart';
import 'ai/external_api_settings.dart';
import 'ai/generation_coordinator.dart';
import 'ai/local_model_runtime.dart';
import 'ai/model_catalog.dart';
import 'ai/model_options.dart';
import 'ai/model_router.dart';
import 'chat/chat_attachment.dart';
import 'chat/answer_check.dart';
import 'chat/chat_language.dart';
import 'chat/tutor_prompts.dart';
import 'study/learning_language.dart';
import 'chat/chat_message.dart';
import 'chat/prompt_context.dart';
import 'chat/streaming_text_controller.dart';
import 'data/attachment_picker.dart';
import 'data/backup_archive.dart';
import 'data/backup_files.dart';
import 'data/local_learning_store.dart';
import 'data/network_status.dart';
import 'l10n/app_localizations.dart';
import 'l10n/language_controller.dart';
import 'path/furigana.dart';
import 'path/curriculum.dart';
import 'path/path_job_runner.dart';
import 'path/path_mastery.dart';
import 'path/path_models.dart';
import 'path/path_order.dart';
import 'path/path_planner.dart';
import 'path/path_pace.dart';
import 'path/path_progress.dart';
import 'path/path_settings.dart';
import 'screens/dictionary_library_screen.dart';
import 'screens/kana_screen.dart';
import 'screens/lesson_screen.dart';
import 'screens/model_test_screen.dart';
import 'screens/placement_chat_screen.dart';
import 'screens/placement_screen.dart';
import 'path/placement.dart';
import 'screens/chat_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/model_download_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/path_screen.dart';
import 'screens/study_library_screen.dart';
import 'screens/settings_overlay.dart';
import 'screens/statistics_screen.dart';
import 'screens/streak_screen.dart';
import 'theme/app_theme.dart';
import 'kana/kana_data.dart';
import 'util/home_widgets.dart';
import 'util/app_log.dart';
import 'util/chat_title.dart';
import 'util/context_compressor.dart';
import 'util/haptics.dart';
import 'util/problem.dart';
import 'util/shell_metrics.dart';
import 'util/startup_trace.dart';
import 'update/app_update.dart';
import 'widgets/custom_theme_dialog.dart';
import 'widgets/update_dialog.dart';
import 'widgets/word_lookup_sheet.dart';
import 'widgets/app_top_bar.dart';
import 'widgets/bottom_morph.dart';
import 'widgets/bubble_reveal.dart';
import 'widgets/chat_history_sheet.dart';
import 'widgets/edge_bleed.dart';
import 'widgets/mode_toggle.dart';
import 'widgets/model_setup_dialog.dart';
import 'widgets/model_too_big_dialog.dart';
import 'widgets/page_morph.dart';
import 'widgets/problem_details.dart';
import 'study/progress.dart';
import 'widgets/reminder_rows.dart';
import 'widgets/tight_space.dart';
import 'widgets/welcome_dialog.dart';

class TutorShell extends StatefulWidget {
  const TutorShell({this.themeController, this.languageController, super.key});

  /// Switches and remembers the colour theme. Null in tests.
  final ThemeController? themeController;

  /// Switches and remembers the UI language. Null in tests.
  final LanguageController? languageController;

  @override
  State<TutorShell> createState() => _TutorShellState();
}

class _TutorShellState extends State<TutorShell> with WidgetsBindingObserver {
  StreamSubscription<ModelDownloadEvent>? _downloadSubscription;
  final Map<String, ModelDownloadEvent> _downloadStates = {};
  Set<String> _installedModelIds = {};
  final List<ChatMessage> _messages = [];
  LocalLearningStore? _store;
  List<Map<String, Object?>> _pastChats = [];
  String? _conversationId;

  /// Short memory of the part of this chat that no longer fits the recent
  /// transcript window. Stored with the conversation.
  String? _conversationSummary;
  String? _pendingStudySetId;
  bool _isGenerating = false;
  bool _restoreContext = false;
  bool _pendingConversationReset = false;
  int _chatViewRevision = 0;
  bool _showMenu = false;

  /// The menu beside the page on wide screens.
  bool _panelOpen = true;
  bool _showOnboarding = false;

  /// The model onboarding waits for; the app stays closed until it is installed.
  String? _awaitedModel;

  /// Got the app killed for memory: only loaded again when the learner asks.
  String? _blockedModel;
  bool _backToModelChoice = false;
  bool _showSettings = false;
  bool _showStreak = false;
  String? _activeTool;
  bool _modelOpen = false;
  HomeMode _homeMode = HomeMode.chat;
  PathPreferences _pathPreferences = const PathPreferences();

  /// The path as written, and as ordered for the learner's goal.
  PathCurriculum? _writtenCurriculum;
  PathCurriculum? _pathCurriculum;
  PathSnapshot? _pathSnapshot;
  String? _pathKanaRowId;
  String? _pathKanaScript;
  PathNode? _pathKanaNode;
  String? _pathModelId;
  bool _returnToPathAfterTool = false;
  bool _streakEnabled = true;
  bool _gamification = true;
  bool _wifiEnabled = true;
  bool _hapticsEnabled = true;
  bool _checkAnswers = false;
  bool _loadingModel = false;
  bool _systemPromptCustomized = false;
  bool _pickingAttachment = false;
  int _streakCount = 0;
  int _dueFlashcards = 0;
  final List<ChatAttachment> _pendingAttachments = [];
  String _systemPrompt = _defaultSystemPrompt;
  late final ExternalApiSettings _externalApi = ExternalApiSettings(
    saveSetting: (key, value) async => _store?.setSetting(key, value),
  )..addListener(_onExternalApiChanged);
  late final ModelRouter _runtime = ModelRouter(
    local: TutorRuntime(),
    client: _externalApi.client,
  );

  /// Models marked with a long press, in the order they were marked.
  List<String> _favoriteModels = const [];

  /// Every model that can be used right now, on the phone or at a provider.
  Set<String> get _availableModelIds => {
    ..._installedModelIds,
    ..._externalApi.modelIds,
  };

  List<ModelOption> get _modelOptions => modelOptions(
    installed: _installedModelIds,
    external: _externalApi.modelIds,
    favorites: _favoriteModels,
  );
  late final GenerationCoordinator _coordinator = GenerationCoordinator(
    runtime: _runtime,
    buildChatPrompt: () async =>
        _store == null ? null : await _buildEffectiveSystemPrompt(_store),
    ensureModelLoaded: _ensureModelLoaded,
    chatModelId: () => _loadedModelId,
    isChatBusy: () => _sendBusy || _isGenerating || _titleTask != null,
    onChatContextLost: () {
      // A message that is being sent already carries the transcript.
      if (_messages.isNotEmpty && !_isGenerating) _restoreContext = true;
    },
  );

  /// Prepares upcoming path lessons. Null until storage is open.
  PathJobRunner? _lessonRunner;
  bool _inForeground = true;
  final TextEditingController _promptController = TextEditingController();
  LearnerProfileNotes _learnerProfile = const LearnerProfileNotes();
  String _selectedModel = ModelCatalog.gemma4E4b.id;

  /// Completes once the startup model preload has finished (or failed), so a
  /// prompt sent right after launch waits for the model instead of erroring.
  final Completer<void> _startupLoad = Completer<void>();
  Future<void> _loadChain = Future<void>.value();
  int _pendingLoads = 0;
  Timer? _idleModel;
  int _quietTicks = 0;

  /// Settings switch: no loading ahead of a message, and none kept waiting.
  bool _energySaver = false;

  /// An answer came from the model that is loaded; only then is it kept.
  bool _modelAnswered = false;
  bool _modelTestOpen = false;
  String? _loadedModelId;
  Future<void>? _titleTask;
  StreamSubscription<String>? _generationSubscription;
  Completer<void>? _generationDone;
  bool _cancelRequested = false;
  bool _promptExpanded = false;

  // One-time "install a model" prompt shown on the main page when no model is
  // available and the learner has not already dealt with the model picker.
  bool _modelsChecked = false;
  bool _modelPromptShown = false;
  bool _modelPromptScheduled = false;

  /// Direction of the last page change: `1` forward, `-1` back. Drives the
  /// shared slide/scale transition between pages.
  int _navDirection = 1;

  /// Rough size of the native conversation, used to start a fresh one before
  /// the on-device context window overflows.
  int _nativeContextTokens = 0;
  static const int _contextTokenBudget = 3200;
  static const int _transcriptTokenBudget = 1200;

  @override
  void initState() {
    super.initState();
    _idleModel = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _releaseModelWhenIdle(),
    );
    WidgetsBinding.instance.addObserver(this);
    _downloadSubscription = _runtime.downloadEvents.listen(
      _onDownloadEvent,
      onError: (Object error) {
        if (mounted) {
          _showProblem('Model download error: {error}', error);
        }
      },
    );
    // Show the UI first; open storage and warm up the model afterwards.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      StartupTrace.mark('first frame');
      _openLearningStore();
    });
  }

  /// Android is short of memory: an idle model goes at the next chance.
  @override
  void didHaveMemoryPressure() {
    _quietTicks = 12;
    _releaseModelWhenIdle();
  }

  /// Lessons are only prepared while the app is visible.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _inForeground = true;
        unawaited(_lessonRunner?.run());
        unawaited(_openFromNotification());
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        // Everything the widgets show has just changed in here, if at all.
        if (state == AppLifecycleState.paused) unawaited(_syncWidgets());
        _inForeground = false;
        unawaited(_coordinator.yieldToChat());
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// The model for lessons: the one chosen for the path if it is installed,
  /// otherwise the chat's. Null while no model is ready.
  String? _lessonModelId() {
    final downloading = _downloadStates.values.any(
      (event) =>
          event.status == ModelDownloadStatus.started ||
          event.status == ModelDownloadStatus.progress,
    );
    if (!_startupLoad.isCompleted || downloading) return null;
    var loaded = _loadedModelId;
    // The path may load the model to prepare its lessons; other pages only use
    // one that is already there.
    if (loaded == null &&
        !_energySaver &&
        _homeMode == HomeMode.path &&
        _activeTool == null &&
        _availableModelIds.contains(_selectedModel) &&
        _selectedModel != _blockedModel) {
      loaded = _selectedModel;
    }
    if (loaded == null) return null;
    final chosen = _pathModelId;
    return chosen != null &&
            chosen != _blockedModel &&
            _availableModelIds.contains(chosen)
        ? chosen
        : loaded;
  }

  Future<void> _startLessonRunner(
    LocalLearningStore store,
    PathCurriculum curriculum,
  ) {
    final runner = PathJobRunner(
      store: store,
      curriculum: curriculum,
      coordinator: _coordinator,
      modelId: _lessonModelId,
      isForeground: () => _inForeground,
      onContentSaved: () async {
        // A tool refreshes the path when it closes.
        if (_activeTool == null) await _refreshPath();
      },
    );
    runner.addListener(() {
      if (mounted) setState(() {});
    });
    _lessonRunner = runner;
    return runner.recover();
  }

  /// The model is free again after an answer or a title.
  Future<void> _afterChatTurn() async {
    try {
      await _coordinator.chatIdle();
    } catch (error) {
      debugPrint('Could not refresh the system prompt: $error');
    }
    await _lessonRunner?.run();
  }

  Future<void> _openLearningStore() async {
    try {
      final store = await LocalLearningStore.open();
      StartupTrace.mark('store open');
      final settings = await store.getSettings(const [
        'system_prompt',
        'selected_model',
        'onboarding_completed',
        'awaited_model',
        'blocked_model',
        'streak_enabled',
        'gamification',
        'energy_saver',
        'check_answers',
        'wifi_only_downloads',
        'haptics_enabled',
        'learner_goal',
        'learner_level',
        'learner_grammar_focus',
        'learner_recurring_mistakes',
        'home_mode',
        ...PathPreferences.settingKeys,
        'path_kana_marks_added',
        'path_paced',
        'path_unit_order',
        'path_goal',
        'path_kana_reviews',
        'path_cards_linked',
        'path_model_id',
        'favorite_models',
        'welcome_2',
        ...ExternalApiSettings.settingKeys,
      ]);
      _favoriteModels = _decodeFavorites(settings['favorite_models']);
      await _externalApi.load(settings);
      StartupTrace.mark('settings');
      final savedPrompt = settings['system_prompt'];
      final savedModel = settings['selected_model'];
      final pathModelVal = settings['path_model_id']?.trim();
      _pathModelId = pathModelVal == null || pathModelVal.isEmpty
          ? null
          : pathModelVal;
      final onboardingCompleted = settings['onboarding_completed'] == 'true';
      final welcomeDue = onboardingCompleted && settings['welcome_2'] != 'true';
      final streakEnabled = settings['streak_enabled'] != 'false';
      final wifiEnabled = settings['wifi_only_downloads'] != 'false';
      final hapticsEnabled = settings['haptics_enabled'] != 'false';
      Haptics.enabled = hapticsEnabled;
      // Load optional learner profile notes from app_settings so the tutor can
      // personalize explanations from the very first turn.
      final loadedProfile = LearnerProfileNotes(
        targetGoal: settings['learner_goal'] ?? '',
        currentLevel: settings['learner_level'] ?? '',
        grammarFocus: settings['learner_grammar_focus'] ?? '',
        recurringMistakes: settings['learner_recurring_mistakes'] ?? '',
      );
      final streakCount = await store.currentStreak();
      StartupTrace.mark('streak');
      var pathPreferences = PathPreferences.fromSettings(settings);
      // Whoever is already on the path is not asked where to begin.
      if (!pathPreferences.placementDone &&
          (await store.getPathLessons()).isNotEmpty) {
        pathPreferences = pathPreferences.copyWith(placementDone: true);
      }
      // Flashcards follow the lessons' kanji switch.
      Furigana.enabled = pathPreferences.showKanji;
      final contentLanguage = _contentLanguage(
        AppLanguage.fromCode(await store.getSetting('language')),
      );
      if ((await store.getSetting('path_content_language') ?? 'en') !=
          contentLanguage) {
        // Lesson text written so far has English translations.
        await store.dropPathContent();
        await store.setSetting('path_content_language', contentLanguage);
      }
      _writtenCurriculum = await _loadPathCurriculum(contentLanguage);
      _pathUnitOrder = _decodeOrder(settings['path_unit_order']);
      _pathGoal = settings['path_goal'] ?? '';
      final pathCurriculum = _writtenCurriculum == null
          ? null
          : _arrangePath(
              _writtenCurriculum!,
              loadedProfile,
              pathPreferences,
              await store.getPathLessons(),
            );
      // Once, for learners from before the voiced and combined kana rows. The
      // written order counts: that is the order they learned in.
      if (_writtenCurriculum != null &&
          settings['path_kana_marks_added'] != '1') {
        await store.markPathNodesDone(
          PathProgress.nodesUpToLastDone(
            _writtenCurriculum!,
            await store.getPathLessons(),
          ),
        );
        await store.setSetting('path_kana_marks_added', '1');
      }
      // Once, for learners from before the lessons were cut into short ones.
      if (_writtenCurriculum != null && settings['path_paced'] != '1') {
        await store.splitPathLessons({
          for (final node in _writtenCurriculum!.nodes)
            if (node.isLesson) node.id: pacedIds(_writtenCurriculum!, node.id),
        });
        await store.setSetting('path_paced', '1');
      }
      // Once: cards of finished lessons share their word's review schedule.
      if (pathCurriculum != null && settings['path_cards_linked'] != '1') {
        await store.linkPathCards({
          for (final word in pathCurriculum.allWords) word.writing: word.id,
        });
        await store.setSetting('path_cards_linked', '1');
      }
      // Once: kana reviews the learner is already past count as done.
      if (pathCurriculum != null && settings['path_kana_reviews'] != '1') {
        await _markPassedKanaReviews(store, pathCurriculum);
        await store.setSetting('path_kana_reviews', '1');
      }
      final pathSnapshot = pathCurriculum == null
          ? null
          : PathProgress.build(
              curriculum: pathCurriculum,
              progress: await store.getPathLessons(),
              kanaProgress: await store.getKanaProgress(),
              wordStats: await store.getPathWordStats(),
              attempts: await store.getPathLessonAttempts(),
              sessions: await store.getPathSessions(),
            );
      StartupTrace.mark('path');
      if (!mounted) return;
      setState(() {
        _store = store;
        _learnerProfile = loadedProfile;
        _homeMode = pathPreferences.homeMode;
        _pathPreferences = pathPreferences;
        _pathCurriculum = pathCurriculum;
        _pathSnapshot = pathSnapshot;
        _showOnboarding = !onboardingCompleted;
        final blocked = settings['blocked_model'];
        if (blocked != null && blocked.isNotEmpty) _blockedModel = blocked;
        final awaited = settings['awaited_model'];
        if (_showOnboarding && awaited != null && awaited.isNotEmpty) {
          _awaitedModel = awaited;
        }
        if (savedModel != null &&
            (ModelCatalog.all.any((model) => model.id == savedModel) ||
                _externalApi.modelIds.contains(savedModel))) {
          _selectedModel = savedModel;
        }
        _systemPrompt =
            savedPrompt != null && !_defaultSystemPrompt.startsWith(savedPrompt)
            ? savedPrompt
            : _defaultSystemPrompt;
        _systemPromptCustomized =
            savedPrompt != null &&
            !_defaultSystemPrompt.startsWith(savedPrompt);
        _streakEnabled = streakEnabled;
        _gamification = settings['gamification'] != 'false';
        _energySaver = settings['energy_saver'] == 'true';
        _wifiEnabled = wifiEnabled;
        _hapticsEnabled = hapticsEnabled;
        _checkAnswers = settings['check_answers'] == 'true';
        _streakCount = streakCount;
      });
      StartupTrace.mark('storage ready');
      _offerStart();
      unawaited(_openFromNotification());
      unawaited(_syncWidgets());
      if (mounted) unawaited(ReminderChannel.refresh(context));
      if (welcomeDue && mounted) {
        await store.setSetting('welcome_2', 'true');
        if (mounted) unawaited(showWelcome(context));
      }
      // Before anything can load a model again.
      final killed = await _modelThatKilledTheApp();
      if (killed != null) await _setBlockedModel(killed);
      // Past chats are only needed when the menu opens. Loading them after the
      // first screen keeps launch snappy even with a long history.
      unawaited(_loadPastChatsSoon());
      unawaited(_refreshDueFlashcards());
      unawaited(_checkForUpdate());
      // Attach the learner's vocabulary snapshot before preloading the model so
      // initial inference already has context on known and due items.
      try {
        await _coordinator.syncChatPrompt();
      } catch (error) {
        // Finding the installed models must not depend on it.
        debugPrint('Could not install the system prompt: $error');
      }
      // The model only writes extra Japanese lesson text.
      if (pathCurriculum != null && LearningLanguage.current.isJapanese) {
        await _startLessonRunner(store, pathCurriculum);
      }
      // Let the first frames render before the heavy model load starts.
      // Changed 400ms to 1200ms so Animations and Screen can load first.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      await _refreshInstalledModels(autoLoad: true);
      StartupTrace.mark('model preload finished');
      if (killed != null &&
          !_showOnboarding &&
          _installedModelIds.contains(killed)) {
        unawaited(_explainModelTooBig(killed));
      }
      unawaited(_planPathOrder());
      final awaited = _awaitedModel;
      if (awaited != null) {
        if (_installedModelIds.contains(awaited)) {
          await _completeOnboarding();
        } else {
          // Picks up where it stopped; a running download ignores this.
          await _downloadModel(awaited, announce: false);
        }
      }
    } catch (error) {
      if (mounted) {
        _showProblem('Could not open local learning storage: {error}', error);
      }
    } finally {
      if (!_startupLoad.isCompleted) _startupLoad.complete();
      unawaited(_lessonRunner?.run());
    }
  }

  /// The path's texts exist in German and English; the English course has
  /// them in every app language.
  static String _contentLanguage(AppLanguage language) {
    final shown = language == AppLanguage.system
        ? AppLanguage.resolve(WidgetsBinding.instance.platformDispatcher.locale)
        : language;
    if (LearningLanguage.current == LearningLanguage.english) {
      return shown == AppLanguage.english ? 'de' : shown.code!;
    }
    return shown == AppLanguage.german ? 'de' : 'en';
  }

  Future<PathCurriculum?> _loadPathCurriculum(String language) async {
    try {
      return await Curriculum.load(
        language,
        learning: LearningLanguage.current,
      );
    } catch (_) {
      return null;
    }
  }

  /// [written] in the learner's order, cut into short lessons.
  PathCurriculum _arrangePath(
    PathCurriculum written,
    LearnerProfileNotes profile,
    PathPreferences preferences,
    Map<String, PathLessonProgress> lessons,
  ) => pacePath(
    orderForGoal(
      written,
      '${_goalFor(profile)} ${preferences.interests.join(' ')}',
      _pathUnitOrder,
      {
        for (final lesson in lessons.values)
          if (lesson.isDone) lesson.lessonId,
      },
    ),
  );

  /// Rebuilds the path from stored progress. Called after a kana row or a
  /// lesson finishes, and when the path mode is opened.
  Future<void> _refreshPath() async {
    final store = _store;
    final written = _writtenCurriculum;
    if (store == null || written == null) return;
    final lessons = await store.getPathLessons();
    final curriculum = _arrangePath(
      written,
      _learnerProfile,
      _pathPreferences,
      lessons,
    );
    _lessonRunner?.curriculum = curriculum;
    final kanaProgress = await store.getKanaProgress();
    final wordStats = await store.getPathWordStats();
    final attempts = await store.getPathLessonAttempts();
    final sessions = await store.getPathSessions();
    if (!mounted) return;
    setState(() {
      _pathCurriculum = curriculum;
      _pathSnapshot = PathProgress.build(
        curriculum: curriculum,
        progress: lessons,
        kanaProgress: kanaProgress,
        wordStats: wordStats,
        attempts: attempts,
        sessions: sessions,
      );
    });
  }

  Future<void> _setHomeMode(HomeMode mode) async {
    if (mode == _homeMode) return;
    Haptics.select();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _homeMode = mode;
      _pathPreferences = _pathPreferences.copyWith(homeMode: mode);
      _navDirection = mode == HomeMode.path ? 1 : -1;
      _showMenu = false;
      _activeTool = null;
      _pendingStudySetId = null;
      _modelOpen = false;
    });
    await _store?.setSetting(
      'home_mode',
      mode == HomeMode.path ? 'path' : 'chat',
    );
    if (mode == HomeMode.path) {
      // Reloading rebuilds the whole path, so let the switch finish first.
      if (_pathPreferences.placementDone) {
        await Future<void>.delayed(ModeToggle.duration);
      }
      await _refreshPath();
      if (!mounted || _homeMode != HomeMode.path) return;
      if (_needsPlacement) {
        setState(() {
          _returnToPathAfterTool = true;
          _activeTool = 'Placement';
          _useQuickPlacement = false;
        });
      }
    } else {
      _maybeShowModelSetupPrompt();
    }
  }

  bool get _needsPlacement => !_pathPreferences.placementDone;

  /// The app can open on the path, so a course without a start is offered one
  /// then too, not only when switching over from the chat.
  void _offerStart() {
    if (!mounted || _showOnboarding || _activeTool != null) return;
    if (_homeMode != HomeMode.path || !_needsPlacement) return;
    if (_pathCurriculum == null) return;
    setState(() {
      _returnToPathAfterTool = true;
      _activeTool = 'Placement';
      _useQuickPlacement = false;
    });
  }

  PathNode? _activeLessonNode;

  void _startPathLesson(PathNode node) {
    Haptics.select();
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _activeTool = 'Lesson';
      _activeLessonNode = node;
      _returnToPathAfterTool = true;
    });
    unawaited(_lessonRunner?.plan(openNodeId: node.id));
  }

  /// Starts a temporary adaptive review node built from [words]. The node is
  /// not part of stored path progress; the lesson player records word results
  /// directly so weak/due words move forward after the review.
  void _startAdaptiveReview(List<PathWord> words, String title) {
    final curriculum = _pathCurriculum;
    if (curriculum == null || words.isEmpty) return;
    _startPathLesson(
      buildAdaptiveReviewNode(
        curriculum: curriculum,
        words: words,
        title: title,
      ),
    );
  }

  /// The learner chose the fixed test instead of the chat.
  bool _useQuickPlacement = false;

  /// One request of the placement chat. Comes before lesson jobs and starts
  /// again when something else needed the model in between.
  Future<String> _askPlacementTutor({
    required String systemPrompt,
    required String prompt,
    void Function(String text)? onText,
  }) async {
    await _startupLoad.future;
    await _coordinator.runForChat(_waitForModelReady);
    // About a minute. After that the chat offers to try again.
    for (var tries = 0; tries < 150; tries++) {
      if (!mounted || _activeTool != 'Placement') break;
      await _coordinator.yieldToChat();
      final model = _loadedModelId;
      if (model == null) throw StateError('No model is loaded');
      try {
        if (!_inForeground) throw const GenerationInterrupted();
        onText?.call('');
        final watch = Stopwatch()..start();
        final reply = await _coordinator.runInBackground(
          modelId: model,
          systemPrompt: systemPrompt,
          body: (ask) => ask(prompt, onText: onText),
        );
        AppLog.path(
          'START CHAT, ${LearningLanguage.current.englishName}, $model, '
          '${watch.elapsed.inSeconds} s\n--- system\n$systemPrompt\n'
          '--- prompt\n$prompt\n--- reply\n$reply',
        );
        return reply;
      } on GenerationInterrupted {
        AppLog.path('Start chat interrupted, try ${tries + 1}');
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    throw const GenerationInterrupted();
  }

  Future<void> _finishPlacement(PlacementResult result) async {
    Haptics.success();
    final updatedPreferences = _pathPreferences.copyWith(
      startUnitId: result.startUnit.id,
      interests: result.interests,
      placementDone: true,
    );
    _pathPreferences = updatedPreferences;
    await _store?.setSetting('path_start_unit', result.startUnit.id);
    await _store?.setSetting('path_interests', result.interests.join(','));
    await _store?.setSetting('path_placement_done', '1');
    await _store?.setSetting('path_notes', result.notes);
    await _store?.setSetting('learner_level', result.level.storageValue);
    // A goal the learner wrote in their profile stays.
    if (result.goal.isNotEmpty && _learnerProfile.targetGoal.trim().isEmpty) {
      await _store?.setSetting('learner_goal', result.goal);
    }
    final profile = await _store?.loadLearnerProfile();
    if (profile != null) _learnerProfile = profile;
    unawaited(_syncEffectiveSystemPrompt());

    // What was said just now counts, also beside an older goal in the profile.
    _pathGoal = result.wish;
    await _store?.setSetting('path_goal', result.wish);
    // An order from an earlier start is about other answers.
    _pathUnitOrder = result.order;
    await _store?.setSetting('path_unit_order', result.order.join(','));
    if (result.order.isNotEmpty) {
      if (_store case final store?) {
        final asked = (await _planInput(store, _writtenCurriculum!)).asked;
        await store.setSetting('path_order_for', asked);
      }
    }

    // What the learner already knows follows the written order.
    final skippedIds = PathProgress.nodesBeforeUnit(
      _writtenCurriculum!,
      result.startUnit.id,
    );
    await _store?.markPathNodesDone([
      for (final id in skippedIds) ...pacedIds(_writtenCurriculum!, id),
    ]);

    await _refreshPath();
    if (_store != null && _pathCurriculum != null) {
      await _markPassedKanaReviews(_store!, _pathCurriculum!);
      await _refreshPath();
    }
    AppLog.path(
      'RESULT start=${result.startUnit.id} level=${result.level.storageValue} '
      '${result.usedTest ? 'quick test=${result.correct}/${result.total}' : 'from the start chat'}\n'
      'skipped as known: ${_writtenCurriculum!.units.where((unit) => unit.order < result.startUnit.order).map((unit) => unit.title).join(', ')}\ngoal: ${result.goal}\n'
      'said: ${result.said}\ninterests: ${result.interests.join(', ')}\n'
      'notes: ${result.notes}\n${_orderForLog()}',
    );
    setState(() {
      _activeTool = null;
    });
    unawaited(_planPathOrder());
  }

  /// The order of the path's units the model decided on, if it has.
  List<String> _pathUnitOrder = const [];

  /// Why the learner said they learn this language, in the start chat.
  String _pathGoal = '';
  bool _planningPath = false;

  /// The answers changed while the model was planning.
  bool _planPathAgain = false;

  static List<String> _decodeOrder(String? stored) =>
      (stored ?? '').split(',').where((id) => id.isNotEmpty).toList();

  String _orderForLog() =>
      'sorted by: ${_pathUnitOrder.isEmpty ? 'keywords only' : 'model order ${_pathUnitOrder.join(', ')} and keywords'}\n'
      'goal used: ${_goalFor(_learnerProfile)}\n'
      'path, with skipped steps: ${_pathCurriculum?.units.map((unit) => '${unit.id} ${unit.title}').join(' > ')}';

  /// What was said in the start chat is about this language and newer than the
  /// profile, so an old goal there does not mix in.
  String _goalFor(LearnerProfileNotes profile) =>
      _pathGoal.trim().isEmpty ? profile.targetGoal.trim() : _pathGoal.trim();

  /// A goal changed in the profile afterwards wins again.
  Future<void> _useNewGoal(LearnerProfileNotes profile) async {
    if (profile.targetGoal.trim() == _learnerProfile.targetGoal.trim()) return;
    _pathGoal = '';
    await _store?.setSetting('path_goal', '');
  }

  /// Has the model sort the units for what the learner said about themselves.
  /// Asked once per answer; without a model the fixed rules stay in charge.
  /// When the chat needs the model in between, the next start tries again.
  Future<void> _planPathOrder() async {
    final store = _store;
    final written = _writtenCurriculum;
    // The start chat orders the path itself and must not be interrupted: two
    // requests taking the model from each other restart its answer for ever.
    // Closing the chat calls this again.
    if (store == null || written == null || _activeTool == 'Placement') return;
    if (_planningPath) {
      _planPathAgain = true;
      return;
    }
    _planningPath = true;
    try {
      final (:goal, :interests, :notes, :asked) = await _planInput(
        store,
        written,
      );
      if (goal.isEmpty && interests.isEmpty && notes.isEmpty) return;
      if (await store.getSetting('path_order_for') == asked) return;
      await _startupLoad.future;
      if (_availableModelIds.isEmpty || _activeTool == 'Placement') return;
      await _coordinator.runForChat(_waitForModelReady);
      String? reply;
      // A lesson being written or the chat may hold the model: wait for it
      // instead of losing the request until the next start.
      for (var tries = 0; tries < 60 && reply == null; tries++) {
        if (_activeTool == 'Placement') return;
        await _coordinator.yieldToChat();
        final model = _loadedModelId;
        if (model == null || !mounted || !_inForeground) return;
        try {
          reply = await _coordinator.runInBackground(
            modelId: model,
            systemPrompt: PathPlanner.systemPrompt,
            body: (ask) => ask(
              PathPlanner.prompt(
                written,
                learning: LearningLanguage.current,
                goal: goal,
                interests: interests,
                notes: notes,
              ),
            ),
          );
        } on GenerationInterrupted {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (reply == null) return;
      final order = PathPlanner.parse(reply, written);
      AppLog.path(
        'PLANNED LATER\ngoal: $goal\ninterests: ${interests.join(', ')}\n'
        '--- reply\n$reply\n--- order: ${order?.join(', ') ?? 'not usable'}',
      );
      if (order == null || !mounted) return;
      // Changed or reset while the model was thinking: the order is about the
      // past.
      if ((await _planInput(store, written)).asked != asked) {
        _planPathAgain = true;
        return;
      }
      _pathUnitOrder = order;
      await store.setSetting('path_unit_order', order.join(','));
      await store.setSetting('path_order_for', asked);
      // A lesson or a tool refreshes the path when it closes.
      if (_activeTool == null) await _refreshPath();
      AppLog.path(_orderForLog());
      if (!mounted || _homeMode != HomeMode.path) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(context.l10n.t('Your path now fits your goal.')),
        ),
      );
    } catch (error) {
      // Interrupted or failed: the rules keep the path usable.
      debugPrint('[path] planning failed: $error');
      AppLog.path('Planning failed: $error');
    } finally {
      _planningPath = false;
      if (_planPathAgain) {
        _planPathAgain = false;
        if (mounted) unawaited(_planPathOrder());
      }
    }
  }

  /// What the order depends on. The unit count is part of `asked`, so new units
  /// get their place too.
  Future<({String goal, List<String> interests, String notes, String asked})>
  _planInput(LocalLearningStore store, PathCurriculum written) async {
    final settings = await store.getSettings(const [
      'path_interests',
      'path_notes',
    ]);
    final goal = _goalFor(_learnerProfile);
    final interests = PathPreferences.fromSettings(settings).interests;
    final notes = settings['path_notes'] ?? '';
    return (
      goal: goal,
      interests: interests,
      notes: notes,
      // 'all': orders from when the model only picked five are asked again.
      asked: [
        'all',
        goal,
        interests.join(','),
        notes,
        written.units.length,
      ].join('|'),
    );
  }

  /// Runs [action] while no lesson is being prepared.
  Future<void> _withoutLessonJobs(Future<void> Function() action) =>
      _lessonRunner?.whilePaused(action) ?? action();

  Future<void> _resetPathMode() async {
    Haptics.success();
    await _withoutLessonJobs(() async => _store?.resetPathMode());
    _pathUnitOrder = const [];
    _pathGoal = '';
    await _store?.setSetting('home_mode', 'path');
    setState(() {
      _pathPreferences = _pathPreferences.copyWith(
        startUnitId: null,
        interests: const [],
        placementDone: false,
      );
      _showSettings = false;
      // The menu lies above every other page, also above the new start.
      _showMenu = false;
      _homeMode = HomeMode.path;
      _navDirection = 1;
      _returnToPathAfterTool = true;
      _activeTool = 'Placement';
      _useQuickPlacement = false;
    });
    await _refreshPath();
  }

  Future<void> _skipToUnit(PathUnit unit) async {
    Haptics.success();
    final skippedIds = PathProgress.nodesBeforeUnit(_pathCurriculum!, unit.id);
    await _store?.markPathNodesDone(skippedIds);
    await _store?.setSetting('path_start_unit', unit.id);
    await _store?.setSetting('path_placement_done', '1');
    _pathPreferences = _pathPreferences.copyWith(
      startUnitId: unit.id,
      placementDone: true,
    );
    await _refreshPath();
    setState(() {});
  }

  Future<void> _setPathModel(String? modelId) async {
    Haptics.select();
    setState(() => _pathModelId = modelId);
    await _store?.setSetting('path_model_id', modelId ?? '');
  }

  /// Opens the Kana trainer on the row behind a path node and returns to the
  /// path afterwards instead of the menu.
  void _startPathKana(PathNode node) {
    Haptics.select();
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _activeTool = 'Kana';
      _pathKanaRowId = node.kanaRowId;
      _pathKanaScript = node.kanaScript;
      _pathKanaNode = node;
      _returnToPathAfterTool = true;
      _pendingStudySetId = null;
    });
    unawaited(_lessonRunner?.plan(openNodeId: node.id));
  }

  /// The step after [node] on the path, if there is one.
  PathNode? _pathNodeAfter(PathNode node) {
    final nodes = _pathCurriculum?.nodes ?? const <PathNode>[];
    final index = nodes.indexWhere((other) => other.id == node.id);
    return index < 0 || index + 1 >= nodes.length ? null : nodes[index + 1];
  }

  /// "Next lesson" after a kana lesson: that counts the row as done on the
  /// path (one star, the trainer keeps tracking mastery) and opens what follows.
  Future<void> _continuePathAfterKana(PathNode node) async {
    final next = _pathNodeAfter(node);
    if (next == null) return;
    final done = _pathSnapshot?.snapshotFor(node.id)?.isDone ?? false;
    if (!done) {
      await _store?.completePathLesson(
        lessonId: node.id,
        stars: 1,
        accuracy: 1,
      );
    }
    if (!mounted) return;
    next.isKana ? _startPathKana(next) : _startPathLesson(next);
    unawaited(_refreshPath());
  }

  /// The path's "Personalization is off" chip leads to the existing model
  /// picker, which lives on the chat page.
  void _openModelPickerFromPath() {
    if (!mounted) return;
    Haptics.tap();
    setState(() {
      _homeMode = HomeMode.chat;
      _pathPreferences = _pathPreferences.copyWith(homeMode: HomeMode.chat);
      _navDirection = -1;
      _modelOpen = true;
    });
    unawaited(_store?.setSetting('home_mode', 'chat'));
  }

  Future<void> _loadPastChatsSoon() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    await _refreshPastChats();
  }

  Future<void> _refreshPastChats() async {
    final store = _store;
    if (store == null) return;
    final chats = await store.getConversations();
    if (mounted) setState(() => _pastChats = chats);
  }

  Future<void> _completeOnboarding() async {
    // Someone who starts with 2.0 has nothing to compare it with.
    await _store?.setSetting('welcome_2', 'true');
    await _store?.setSetting('onboarding_completed', 'true');
    await _store?.setSetting('awaited_model', '');
    if (mounted) {
      setState(() {
        _navDirection = 1;
        _showOnboarding = false;
        _awaitedModel = null;
        _backToModelChoice = false;
      });
      _offerStart();
      unawaited(_planPathOrder());
      _maybeShowModelSetupPrompt();
    }
  }

  /// Offers a newer GitHub release, once per start.
  Future<void> _checkForUpdate() async {
    if (!Platform.isAndroid) return;
    final update = await AppUpdate.check();
    // Never over a lesson or the first start; the next start asks again.
    if (update == null || !mounted || _showOnboarding || _activeTool != null) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(update: update),
    );
  }

  /// Nudges the learner to install a local model once, on the main page, when
  /// nothing is installed yet. The dialog waits for a frame so it never opens
  /// on top of onboarding or a page transition.
  void _maybeShowModelSetupPrompt() {
    if (!mounted || _modelPromptShown || _modelPromptScheduled) return;
    if (!_modelsChecked || _availableModelIds.isNotEmpty) return;
    if (_showOnboarding || _showMenu || _showSettings || _showStreak) return;
    if (_activeTool != null) return;
    if (_homeMode == HomeMode.path) return;
    _modelPromptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _modelPromptScheduled = false;
      if (!mounted || _modelPromptShown) return;
      if (!_modelsChecked || _availableModelIds.isNotEmpty) return;
      if (_showOnboarding || _showMenu || _showSettings || _showStreak) return;
      if (_activeTool != null) return;
      if (_homeMode == HomeMode.path) return;
      _modelPromptShown = true;
      unawaited(
        showModelSetupDialog(context, onInstall: _openModelPickerFromPrompt),
      );
    });
  }

  /// Opens the model picker from the setup prompt so the learner can start the
  /// download without hunting through the menu.
  void _openModelPickerFromPrompt() {
    if (!mounted) return;
    Haptics.tap();
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _showSettings = false;
      _showStreak = false;
      _modelOpen = true;
    });
  }

  Future<void> _finishOnboarding(String modelId) async {
    await _store?.setSetting('selected_model', modelId);
    if (mounted) setState(() => _selectedModel = modelId);
    // Onboarding already asked about models; never stack the main-page prompt
    // on top of the download it may have just started.
    _modelPromptShown = true;
    if (_installedModelIds.contains(modelId)) {
      await _selectModel(modelId);
      await _completeOnboarding();
      return;
    }
    await _store?.setSetting('awaited_model', modelId);
    if (!mounted) return;
    setState(() => _awaitedModel = modelId);
    await _downloadModel(modelId, announce: false);
  }

  /// Back from the waiting page: stops the download and offers the models again.
  Future<void> _chooseOtherModel() async {
    final id = _awaitedModel;
    if (id == null) return;
    try {
      await _runtime.cancelDownload(id);
    } catch (_) {
      // Nothing was running.
    }
    await _store?.setSetting('awaited_model', '');
    if (!mounted) return;
    setState(() {
      _awaitedModel = null;
      _backToModelChoice = true;
    });
  }

  Future<void> _selectTheme(AppThemeId id) async {
    Haptics.select();
    final controller = widget.themeController;
    if (controller == null) return;
    await controller.select(id);
    if (id == AppThemeId.custom && mounted) {
      await showDialog<void>(
        context: context,
        barrierColor: Colors.black26,
        builder: (_) => CustomThemeDialog(controller: controller),
      );
    }
  }

  Future<void> _selectAppearance(AppAppearance appearance) async {
    Haptics.select();
    final controller = widget.themeController;
    if (controller == null) return;
    await controller.selectAppearance(appearance);
  }

  Future<void> _selectLanguage(AppLanguage language) async {
    Haptics.select();
    final controller = widget.languageController;
    if (controller == null) return;
    await controller.select(language);
    final store = _store;
    final content = _contentLanguage(language);
    if (store == null || _writtenCurriculum?.language == content) return;
    await _withoutLessonJobs(() async {
      await store.dropPathContent();
      await store.setSetting('path_content_language', content);
    });
    _writtenCurriculum = await _loadPathCurriculum(content);
    await _refreshPath();
    unawaited(_lessonRunner?.plan());
  }

  Future<void> _restartOnboarding() async {
    await _store?.setSetting('onboarding_completed', 'false');
    if (!mounted) return;
    setState(() {
      _showOnboarding = true;
      _showMenu = false;
      _showSettings = false;
      _showStreak = false;
      _activeTool = null;
      _modelOpen = false;
      _pendingAttachments.clear();
      _navDirection = 1;
    });
  }

  Future<void> _startNewChat() async {
    Haptics.select();
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_refreshStreak());
    setState(() {
      _conversationId = null;
      _conversationSummary = null;
      _messages.clear();
      _restoreContext = false;
      _nativeContextTokens = 0;
      _showMenu = false;
      _activeTool = null;
      _pendingStudySetId = null;
      _modelOpen = false;
      _pendingAttachments.clear();
      _chatViewRevision++;
      _homeMode = HomeMode.chat;
      _pathPreferences = _pathPreferences.copyWith(homeMode: HomeMode.chat);
      _navDirection = 1;
    });
    unawaited(_store?.setSetting('home_mode', 'chat') ?? Future.value());
    if (_isGenerating) {
      _pendingConversationReset = true;
    } else {
      await _coordinator.resetChat();
      // Refresh learner progress so the new chat starts with up-to-date mastery.
      await _syncEffectiveSystemPrompt();
    }
  }

  Future<void> _openPastChat(String conversationId) async {
    Haptics.select();
    final store = _store;
    if (store == null) return;
    final records = await store.getMessages(conversationId);
    if (_isGenerating) {
      _pendingConversationReset = true;
    } else {
      await _coordinator.resetChat();
    }
    final messages = records
        .map(
          (record) => ChatMessage(
            role: record['role'] == 'user'
                ? ChatMessageRole.user
                : ChatMessageRole.assistant,
            text: '${record['content'] ?? ''}',
            toolName: record['tool_name'] as String?,
            actionSetId: record['activity_set_id'] as String?,
            actionLabel: record['activity_link_label'] as String?,
            attachments: ChatAttachment.listFromJson(
              record['attachments_json'],
            ),
            isCompactionMarker: record['is_compaction_marker'] == 1,
          ),
        )
        .toList();
    final summary = await store.getConversationSummary(conversationId);
    if (!mounted) return;
    setState(() {
      _conversationId = conversationId;
      _conversationSummary = summary;
      _messages
        ..clear()
        ..addAll(messages);
      _restoreContext = messages.isNotEmpty;
      _nativeContextTokens = 0;
      _showMenu = false;
      _activeTool = null;
      _pendingStudySetId = null;
      _modelOpen = false;
      _pendingAttachments.clear();
      _chatViewRevision++;
      _homeMode = HomeMode.chat;
      _pathPreferences = _pathPreferences.copyWith(homeMode: HomeMode.chat);
      _navDirection = 1;
    });
    unawaited(_store?.setSetting('home_mode', 'chat') ?? Future.value());
  }

  void _lookUpWords(String text) {
    final store = _store;
    if (store == null) return;
    Haptics.select();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => WordLookupSheet(
        text: text,
        store: store,
        onOpenDictionary: () {
          Navigator.pop(sheetContext);
          setState(() {
            _navDirection = 1;
            _activeTool = 'Dictionary';
          });
        },
      ),
    );
  }

  void _openStudySet(String toolName, String setId) {
    Haptics.select();
    setState(() {
      _navDirection = 1;
      _activeTool = toolName == 'Flashcards' ? 'Flashcards' : 'Quizzes';
      _pendingStudySetId = setId;
      _showMenu = false;
    });
  }

  Future<void> _openFromNotification() async {
    if (_store == null || _showOnboarding) return;
    final target = await ReminderChannel.takeOpened();
    if (target == null || !mounted) return;
    if (target == 'streak') return _openStreak();
    setState(() {
      _showSettings = false;
      _showStreak = false;
      _showMenu = false;
    });
    switch (target) {
      case 'flashcards':
        _openTool('Flashcards');
      case 'dictionary':
        _openTool('Dictionary');
      case 'kana':
        _openTool('Kana');
      case 'chat' || 'path' || 'lesson':
        setState(() => _activeTool = null);
        await _setHomeMode(target == 'chat' ? HomeMode.chat : HomeMode.path);
        final next = _pathSnapshot?.current?.node;
        if (target != 'lesson' || next == null || _needsPlacement) return;
        if (!mounted) return;
        next.isKana ? _startPathKana(next) : _startPathLesson(next);
    }
  }

  Future<void> _syncWidgets() async {
    if (_store == null || !mounted) return;
    final learning = LearningLanguage.current;
    final script = switch (learning) {
      LearningLanguage.korean => KanaScript.hangul,
      LearningLanguage.japanese => KanaScript.kanji,
      _ => null,
    };
    await HomeWidgets.push(
      HomeWidgets.data(
        l10n: context.l10n,
        theme: widget.themeController?.id ?? AppThemeId.sakura,
        appearance: widget.themeController?.appearance ?? AppAppearance.system,
        learning: learning,
        // Kana and Hangul letters; other courses show a word of the path.
        characters: script != null
            ? [for (final k in KanaData.forScript(script)) (k.char, k.romaji)]
            : [
                for (final word in _pathCurriculum?.allWords ?? <PathWord>[])
                  (word.writing, word.meaning),
              ],
        path: _pathSnapshot,
      ),
    );
  }

  void _openTool(String tool) {
    Haptics.select();
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _activeTool = tool;
      _pendingStudySetId = null;
      _returnToPathAfterTool = false;
      _pathKanaRowId = null;
      _pathKanaScript = null;
      _pathKanaNode = null;
    });
  }

  void _onMenuAction(String action) {
    switch (action) {
      case 'new_chat':
        _startNewChat();
        return;
      case 'dictionary':
        _openTool('Dictionary');
        return;
      case 'kana':
        _openTool('Kana');
        return;
      case 'flashcards':
        _openTool('Flashcards');
        return;
      case 'quizzes':
        _openTool('Quizzes');
        return;
      case 'statistics':
        _openTool('Statistics');
        unawaited(_refreshPath());
        return;
      case 'learning_language':
        unawaited(_switchLearningLanguage());
        return;
    }
  }

  /// Everything on screen belongs to one language, so the app restarts into
  /// the other one.
  Future<void> _switchLearningLanguage() async {
    final store = _store;
    if (store == null) return;
    final language = await showLearningLanguageSheet(context);
    if (language == null || language == LearningLanguage.current) return;
    await _restartInto(language);
  }

  Future<void> _restartInto(LearningLanguage language) async {
    final store = _store;
    if (store == null) return;
    _stopGeneration();
    await _withoutLessonJobs(
      () => store.setSetting('learning_language', language.code),
    );
    await const BackupFiles().restartApp();
  }

  /// Opens the searchable chat list above the current page.
  Future<void> _openChatHistory() async {
    final store = _store;
    if (store == null) {
      _showMessage(
        context.l10n.t('Still starting up - try again in a moment.'),
      );
      return;
    }
    Haptics.select();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ChatHistorySheet(
        loadChats: store.searchConversations,
        loadMessages: store.getMessages,
        deleteChat: store.deleteConversation,
        onOpen: (conversationId) {
          Navigator.pop(sheetContext);
          unawaited(_openPastChat(conversationId));
        },
        onDeleted: _onChatDeleted,
        onMessage: _showMessage,
      ),
    );
  }

  void _onChatDeleted(String conversationId) {
    unawaited(_refreshPastChats());
    if (_conversationId != conversationId) return;
    setState(() {
      _conversationId = null;
      _conversationSummary = null;
      _messages.clear();
      _restoreContext = false;
      _nativeContextTokens = 0;
      _chatViewRevision++;
      _navDirection = 1;
    });
    unawaited(_coordinator.resetChat());
    unawaited(_syncEffectiveSystemPrompt());
  }

  Future<void> _openModelTest() async {
    _modelTestOpen = true;
    _stopGeneration();
    // The test takes the engine, so nothing else may be using it.
    await _coordinator.yieldToChat();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ModelTestScreen(
          models: [
            for (final model in ModelCatalog.all)
              if (_installedModelIds.contains(model.id)) model,
          ],
        ),
      ),
    );
    _modelTestOpen = false;
    if (!mounted) return;
    // The test closed the engine. Load the model again, with the transcript.
    _loadedModelId = null;
    if (_messages.isNotEmpty) _restoreContext = true;
    await _refreshInstalledModels(autoLoad: true);
  }

  /// Deletes everything and restarts the app like a new installation. Does not
  /// return when it works, because the process ends.
  Future<void> _resetApp({required bool keepModels}) async {
    try {
      _stopGeneration();
      await const MethodChannel(
        'app.tutor/app',
      ).invokeMethod<void>('reset', {'keepModels': keepModels});
    } catch (error) {
      Haptics.warning();
      _showProblem('Could not reset user data: {error}', error);
    }
  }

  Future<void> _markPassedKanaReviews(
    LocalLearningStore store,
    PathCurriculum path,
  ) async {
    final lessons = await store.getPathLessons();
    await store.markPathNodesDone(
      passedKanaReviews(path, {
        for (final MapEntry(:key, :value) in lessons.entries)
          if (value.status == 'done') key,
      }),
    );
  }

  Future<void> _backUp() async {
    final store = _store;
    if (store == null) return;
    File? file;
    try {
      final (backup, pictures) = await store.createBackup();
      final day = backup.createdAt.toIso8601String().substring(0, 10);
      file = File('${Directory.systemTemp.path}/tutor-backup.json');
      await BackupArchive.write(file, backup, pictures);
      final saved = await const BackupFiles().save(
        'tutor-backup-$day.json',
        file,
      );
      if (saved && mounted) _showMessage(context.l10n.t('Backup saved.'));
    } catch (error) {
      Haptics.warning();
      _showProblem('Could not back up your data: {error}', error);
    } finally {
      // It holds the chats: no second copy stays behind.
      if (file != null && await file.exists()) await file.delete();
    }
  }

  Future<void> _restore() async {
    final store = _store;
    if (store == null) return;
    const files = BackupFiles();
    File? file;
    try {
      file = await files.open();
      if (file == null || !mounted) return;
      final source = file;
      final backup = await BackupArchive.read(
        source,
        maxSchema: store.schemaVersion,
      );
      if (!await _confirmRestore(backup.createdAt)) return;
      _stopGeneration();
      await _withoutLessonJobs(
        () => store.restoreBackup(
          backup,
          pictures: BackupArchive.pictures(source),
        ),
      );
      await source.delete();
      await files.restartApp();
    } on FormatException catch (error) {
      Haptics.warning();
      if (mounted) _showMessage(context.l10n.t(error.message));
    } catch (error) {
      Haptics.warning();
      _showProblem('Could not restore your data: {error}', error);
    } finally {
      if (file != null && await file.exists()) await file.delete();
    }
  }

  Future<bool> _confirmRestore(DateTime createdAt) async {
    final l10n = context.l10n;
    final date = MaterialLocalizations.of(context).formatMediumDate(createdAt);
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.settings_backup_restore_rounded),
            title: Text(l10n.t('Restore this backup?')),
            content: Text(
              l10n.t(
                'Your chats, flashcards, quizzes, path, streak and settings are replaced by the backup from {date}. The app then starts again.',
                {'date': date},
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.t('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.t('Restore')),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void dispose() {
    _idleModel?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _lessonRunner?.dispose();
    _externalApi.dispose();
    _downloadSubscription?.cancel();
    _generationSubscription?.cancel();
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _refreshInstalledModels({bool autoLoad = false}) async {
    try {
      final models = await _runtime.getInstalledModels();
      if (!mounted) return;
      setState(() {
        _installedModelIds = models.map((model) => model.id).toSet();
        _modelsChecked = true;
      });
      _maybeShowModelSetupPrompt();
      final available = _availableModelIds;
      if (available.isEmpty || !autoLoad) return;
      final saved = await _store?.getSetting('selected_model');
      final usable = available.where((id) => id != _blockedModel);
      if (usable.isEmpty) return;
      final modelToLoad = usable.contains(saved) ? saved! : usable.first;
      setState(() => _selectedModel = modelToLoad);
      // A model on the phone waits until the learner starts typing, so the
      // app stays smooth for everything else.
      if (isExternalModel(modelToLoad)) await _ensureModelLoaded(modelToLoad);
      if (saved != modelToLoad) {
        await _store?.setSetting('selected_model', modelToLoad);
      }
    } catch (error) {
      debugPrint('[startup] model preload failed: $error');
      // The picker remains usable if the native runtime is not available.
    }
  }

  void _onDownloadEvent(ModelDownloadEvent event) {
    if (!mounted) return;
    final previous = _downloadStates[event.modelId];
    final wasActive =
        previous != null &&
        previous.status != ModelDownloadStatus.completed &&
        previous.status != ModelDownloadStatus.failed;
    setState(() => _downloadStates[event.modelId] = event);
    if (event.status == ModelDownloadStatus.completed) {
      unawaited(
        _refreshInstalledModels().then((_) async {
          if (mounted &&
              _awaitedModel == event.modelId &&
              _installedModelIds.contains(event.modelId)) {
            // Someone who is watching gets the ending of the waiting page.
            final lifecycle = WidgetsBinding.instance.lifecycleState;
            if ((lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
                !MediaQuery.disableAnimationsOf(context)) {
              await Future<void>.delayed(
                ModelDownloadScreen.finaleDuration +
                    const Duration(milliseconds: 300),
              );
              if (!mounted) return;
            }
            await _completeOnboarding();
            if (mounted) await _selectModel(event.modelId);
          } else if (mounted && wasActive && _selectedModel == event.modelId) {
            await _selectModel(event.modelId);
          }
        }),
      );
      // Only announce downloads that finished during this session.
      if (wasActive) {
        Haptics.success();
        _showMessage(
          context.l10n.t('{name} is ready to use.', {
            'name': _modelName(event.modelId),
          }),
        );
      }
    } else if (event.status == ModelDownloadStatus.failed) {
      Haptics.warning();
      _showMessage(
        context.l10n.t('Download failed: {error}', {
          'error': event.message ?? context.l10n.t('Please try again.'),
        }),
      );
    }
  }

  String _modelName(String id) => modelDisplayName(id);

  static List<String> _decodeFavorites(String? stored) {
    try {
      final ids = jsonDecode(stored ?? '[]');
      return ids is List ? ids.whereType<String>().toList() : const [];
    } on FormatException {
      return const [];
    }
  }

  void _toggleFavoriteModel(String id) {
    Haptics.success();
    setState(() {
      _favoriteModels = _favoriteModels.contains(id)
          ? _favoriteModels.where((favorite) => favorite != id).toList()
          : [..._favoriteModels, id];
    });
    unawaited(
      _store?.setSetting('favorite_models', jsonEncode(_favoriteModels)),
    );
  }

  /// Providers were added, removed or switched off. The chat falls back to a
  /// model on the phone when its own is gone.
  void _onExternalApiChanged() {
    if (!mounted) return;
    setState(() {});
    if (!isExternalModel(_selectedModel) ||
        _availableModelIds.contains(_selectedModel)) {
      return;
    }
    final local = _installedModelIds
        .where((id) => id != _blockedModel)
        .firstOrNull;
    setState(() => _selectedModel = local ?? ModelCatalog.gemma4E4b.id);
    _loadedModelId = null;
    if (local != null) unawaited(_selectModel(local));
  }

  Future<void> _downloadModel(String id, {bool announce = true}) async {
    final l10n = context.l10n;
    final model = ModelCatalog.all.where((item) => item.id == id).firstOrNull;
    if (model == null) return;
    if (_wifiEnabled) {
      final onWifi = await NetworkStatus.isWifiConnected();
      if (!mounted) return;
      if (onWifi == false) {
        Haptics.warning();
        _showMessage(
          context.l10n.t(
            'Downloads are paused while you are not on Wi-Fi. Connect to Wi-Fi or turn off “Download over Wi-Fi only” in Settings.',
          ),
        );
        return;
      }
    }
    try {
      await _runtime.downloadModel(
        modelId: model.id,
        modelName: model.name,
        modelUri: model.downloadUri,
      );
      Haptics.tap();
      if (!announce) return;
      _showMessage(
        l10n.t('Starting {name} download. You can continue using the app.', {
          'name': model.name,
        }),
      );
    } catch (error) {
      Haptics.warning();
      _showProblem('Could not start download: {error}', error);
    }
  }

  Future<String?> _modelThatKilledTheApp() async {
    try {
      return await const MethodChannel(
        'app.tutor/app',
      ).invokeMethod<String>('memoryKill');
    } catch (_) {
      return null; // Android only.
    }
  }

  Future<void> _setBlockedModel(String? id) async {
    _blockedModel = id;
    await _store?.setSetting('blocked_model', id ?? '');
  }

  Future<void> _explainModelTooBig(String id) async {
    final choice = await showModelTooBigDialog(
      context,
      modelName: _modelName(id),
    );
    if (!mounted) return;
    if (choice == ModelTooBigChoice.retry) {
      await _selectModel(id);
    } else if (choice == ModelTooBigChoice.delete) {
      // The picker below replaces the "install a model" prompt.
      _modelPromptShown = true;
      await _deleteModel(id);
      if (mounted && _availableModelIds.isEmpty) _openModelPickerFromPrompt();
    }
  }

  Future<void> _selectModel(String id) async {
    final l10n = context.l10n;
    // Choosing it is asking for another try.
    if (id == _blockedModel) await _setBlockedModel(null);
    if (!_availableModelIds.contains(id)) {
      _showMessage(
        l10n.t('Download {name} before selecting it.', {
          'name': _modelName(id),
        }),
      );
      return;
    }
    if (!isExternalModel(id)) {
      _showMessage(
        l10n.t('Loading {name} on this device…', {'name': _modelName(id)}),
      );
    }
    try {
      await _coordinator.runForChat(() => _ensureModelLoaded(id));
      if (!mounted) return;
      setState(() {
        _selectedModel = id;
        _modelOpen = false;
      });
      await _store?.setSetting('selected_model', id);
      _showMessage(l10n.t('{name} is ready.', {'name': _modelName(id)}));
    } catch (error) {
      _showProblem('Could not load model: {error}', error);
    }
  }

  /// The answers from onboarding; what was not chosen stays as it was.
  Future<void> _saveAbout(String goal, String level) async {
    final profile = _learnerProfile.copyWith(
      targetGoal: goal.isEmpty ? null : goal,
      currentLevel: level.isEmpty ? null : level,
    );
    await _useNewGoal(profile);
    setState(() => _learnerProfile = profile);
    await _store?.saveLearnerProfile(profile);
    // The path puts the units that fit the goal first.
    await _refreshPath();
    unawaited(_planPathOrder());
  }

  Future<void> _saveLearnerProfile(LearnerProfileNotes profile) async {
    final l10n = context.l10n;
    final store = _store;
    if (store == null) return;
    await store.saveLearnerProfile(profile);
    await _useNewGoal(profile);
    if (mounted) {
      setState(() => _learnerProfile = profile);
      _showMessage(l10n.t('Learner profile updated.'));
    }
    await _syncEffectiveSystemPrompt();
    unawaited(_planPathOrder());
  }

  Future<void> _reloadLearnerProfile() async {
    final store = _store;
    if (store == null) return;
    final updated = await store.loadLearnerProfile();
    await _useNewGoal(updated);
    if (mounted && updated != _learnerProfile) {
      setState(() => _learnerProfile = updated);
      _showMessage(context.l10n.t('Learner profile updated.'));
      await _syncEffectiveSystemPrompt();
    }
  }

  Future<void> _saveSystemPrompt(String prompt) async {
    final l10n = context.l10n;
    // A new prompt starts a new native conversation, which would cut off the
    // answer that is being written.
    if (_isGenerating) {
      _showMessage(l10n.t('Please wait for the current answer to finish.'));
      return;
    }
    try {
      final cleaned = prompt.trim();
      // Inject current vocabulary mastery into the runtime prompt without
      // polluting the user-editable base prompt stored in settings.
      final effectivePrompt = await _buildEffectiveSystemPrompt(
        _store,
        basePrompt: cleaned,
      );
      await _coordinator.applyChatPrompt(effectivePrompt);
      await _store?.setSetting('system_prompt', cleaned);
      if (mounted) {
        setState(() {
          _systemPrompt = cleaned;
          _systemPromptCustomized = cleaned != _defaultSystemPrompt;
        });
      }
      _showMessage(l10n.t('System prompt updated.'));
    } catch (error) {
      _showProblem('Could not update system prompt: {error}', error);
    }
  }

  String get _appLanguageName => mounted
      ? context.l10n.language.englishName
      : AppLanguage.english.englishName;

  Future<String> _buildEffectiveSystemPrompt(
    LocalLearningStore? store, {
    String? basePrompt,
  }) async {
    final rawBase =
        '${chatLanguageRule(null, _appLanguageName)}\n\n'
        '${(basePrompt ?? _systemPrompt).trim()}';
    if (store == null) return rawBase;

    final snapshot = await store.getVocabularySnapshot();

    final vocabSection = snapshot.totalCount == 0
        ? ''
        : '''

[Learner Progress Context — Internal Reference Only]
- Flashcards: ${snapshot.totalCount} total | ${snapshot.masteredCount} mastered | ${snapshot.learningCount} learning | ${snapshot.dueCount} due
- Sample mastered items: ${snapshot.masteredSamples.isEmpty ? 'none yet' : snapshot.masteredSamples.join(', ')}
- Priority learning/due items: ${snapshot.learningOrDueSamples.isEmpty ? 'none right now' : snapshot.learningOrDueSamples.join(', ')}
- Guidance: Naturally build on mastered items, weave in learning/due items when relevant, and do not dump this list verbatim.''';

    final profile = _learnerProfile;
    final profileLines = <String>[
      if (profile.targetGoal.trim().isNotEmpty)
        '- Target goal: ${profile.targetGoal.trim()}',
      if (profile.currentLevel.trim().isNotEmpty)
        '- Current level: ${profile.currentLevel.trim()}',
      if (profile.grammarFocus.trim().isNotEmpty)
        '- Grammar focus: ${profile.grammarFocus.trim()}',
      if (profile.recurringMistakes.trim().isNotEmpty)
        '- Recurring mistakes to watch for: ${profile.recurringMistakes.trim()}',
    ];

    // Append learner profile context only when at least one note is configured.
    final profileSection = profileLines.isEmpty
        ? ''
        : '''

[Learner Profile — Internal Reference Only]
${profileLines.join('\n')}
- Guidance: Tailor examples and gentle corrections to these notes without lecturing or repeating them mechanically.''';

    if (vocabSection.isEmpty && profileSection.isEmpty) {
      return rawBase;
    }

    return withContext(rawBase, '$vocabSection$profileSection');
  }

  /// Refreshes the runtime system prompt with the latest learner progress
  /// while keeping [_systemPrompt] untouched for the settings editor.
  Future<void> _syncEffectiveSystemPrompt() => _coordinator.syncChatPrompt();

  Future<void> _resetSystemPrompt() async =>
      _saveSystemPrompt(_defaultSystemPrompt);

  Future<void> _deleteModel(String modelId) async {
    final l10n = context.l10n;
    try {
      await _coordinator.runForChat(() => _runtime.deleteModel(modelId));
      if (modelId == _blockedModel) await _setBlockedModel(null);
      if (_loadedModelId == modelId) _loadedModelId = null;
      final remaining = {..._installedModelIds}..remove(modelId);
      if (_selectedModel == modelId) {
        await _store?.setSetting('selected_model', '');
      }
      if (mounted) setState(() => _installedModelIds = remaining);
      _showMessage(
        l10n.t('{name} removed from this device.', {
          'name': _modelName(modelId),
        }),
      );
      if (_selectedModel == modelId && remaining.isNotEmpty) {
        await _refreshInstalledModels(autoLoad: true);
      }
    } catch (error) {
      _showProblem('Could not remove model: {error}', error);
    }
  }

  Future<void> _recordLearningActivity(int xp) async {
    final store = _store;
    if (store == null) return;
    await store.addXp(xp);
    await store.recordLearningActivity();
    final count = await store.currentStreak();
    if (mounted) setState(() => _streakCount = count);
  }

  Future<void> _refreshStreak() async {
    final store = _store;
    if (store == null) return;
    final count = await store.currentStreak();
    if (mounted && count != _streakCount) setState(() => _streakCount = count);
  }

  /// New or overdue flashcards, shown as a badge in the menu.
  Future<void> _refreshDueFlashcards() async {
    final store = _store;
    if (store == null) return;
    final due = await store.dueFlashcardCount();
    if (mounted && due != _dueFlashcards) {
      setState(() => _dueFlashcards = due);
    }
    // Keep the tutors learner context in sync whenever flashcard progress updates
    await _syncEffectiveSystemPrompt();
  }

  Future<void> _openStreak() async {
    if (_store == null) {
      _showMessage(
        context.l10n.t('Still starting up - try again in a moment.'),
      );
      return;
    }
    Haptics.select();
    FocusManager.instance.primaryFocus?.unfocus();
    await _refreshStreak();
    if (!mounted) return;
    setState(() {
      _showStreak = true;
      _showMenu = false;
      _showSettings = false;
      _modelOpen = false;
    });
  }

  void _closeStreak() {
    if (!_showStreak) return;
    setState(() => _showStreak = false);
    _maybeShowModelSetupPrompt();
  }

  /// Leaves a study tool and returns to the menu, refreshing its due badge.
  void _closeStudyTool() {
    Haptics.select();
    // Leaving the path's own start unfinished leads back to the chat, not to a
    // path that was never set up.
    if (_activeTool == 'Placement' &&
        _returnToPathAfterTool &&
        !_pathPreferences.placementDone) {
      _returnToPathAfterTool = false;
      unawaited(_setHomeMode(HomeMode.chat));
      return;
    }
    if (_returnToPathAfterTool) {
      _returnToPathAfterTool = false;
      setState(() {
        _navDirection = -1;
        _activeTool = null;
        _pathKanaRowId = null;
        _pathKanaScript = null;
        _pathKanaNode = null;
        _pathKanaNode = null;
        _pendingStudySetId = null;
        _showMenu = false;
      });
      unawaited(_refreshDueFlashcards());
      unawaited(_refreshPath());
      unawaited(_lessonRunner?.plan());
      return;
    }
    setState(() {
      _navDirection = -1;
      _activeTool = null;
      _pendingStudySetId = null;
      _showMenu = true;
    });
    unawaited(_refreshDueFlashcards());
  }

  /// Jumps from the dictionary straight into a deck that just got a new card.
  void _openFlashcardsSet(String setId) {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    Haptics.select();
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _activeTool = 'Flashcards';
      _pendingStudySetId = setId;
    });
    unawaited(_refreshDueFlashcards());
  }

  /// Opens the gallery and stores the chosen picture with the pending message.
  Future<void> _pickAttachment() async {
    final l10n = context.l10n;
    if (_pickingAttachment) return;
    if (_pendingAttachments.length >= 4) {
      _showMessage(l10n.t('You can attach up to 4 images.'));
      return;
    }
    _pickingAttachment = true;
    try {
      final attachment = await AttachmentPicker.pickImage();
      if (attachment != null && mounted) {
        Haptics.tap();
        setState(() => _pendingAttachments.add(attachment));
      }
    } on MissingPluginException {
      _showMessage(
        l10n.t('Image attachments are available in the Android app.'),
      );
    } catch (error) {
      Haptics.warning();
      _showProblem('Could not attach that image: {error}', error);
    } finally {
      _pickingAttachment = false;
    }
  }

  void _removeAttachment(int index) {
    if (index < 0 || index >= _pendingAttachments.length) return;
    setState(() => _pendingAttachments.removeAt(index));
  }

  /// Loads a model once. Concurrent requests are queued, and asking for the
  /// model that is already loaded returns immediately.
  Future<void> _ensureModelLoaded(String id) {
    if (_loadedModelId == id) return Future<void>.value();
    if (id == _blockedModel) {
      return Future<void>.error(const NoModelReadyException());
    }
    final next = _loadChain.catchError((Object _) {}).then((_) async {
      if (_loadedModelId == id) return;
      _pendingLoads++;
      if (mounted) setState(() => _loadingModel = true);
      final stopwatch = Stopwatch()..start();
      try {
        _loadedModelId = null;
        await _runtime.loadModel(id);
        _loadedModelId = id;
        _modelAnswered = false;
        StartupTrace.mark(
          'model $id loaded in ${stopwatch.elapsedMilliseconds} ms',
        );
      } finally {
        _pendingLoads--;
        if (mounted && _pendingLoads == 0) {
          setState(() => _loadingModel = false);
        }
      }
    });
    _loadChain = next;
    return next;
  }

  /// The chat's model, loaded now if it is not.
  Future<void> _waitForModelReady() async {
    if (_availableModelIds.contains(_selectedModel) &&
        _selectedModel != _blockedModel) {
      return _ensureModelLoaded(_selectedModel);
    }
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    while (_loadingModel && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (_loadedModelId == null) {
      throw const NoModelReadyException();
    }
  }

  /// The learner tapped into the chat input: have the model ready for them.
  Future<void> _preloadChatModel() async {
    if (_energySaver ||
        _isGenerating ||
        !_availableModelIds.contains(_selectedModel)) {
      return;
    }
    try {
      await _coordinator.runForChat(_waitForModelReady);
    } catch (error) {
      // Sending the message reports it.
      debugPrint('Could not load the model: $error');
    }
  }

  /// Nobody types, nothing is being written and no screen needs the model.
  bool get _modelIdle =>
      mounted &&
      View.of(context).viewInsets.bottom == 0 &&
      !_sendBusy &&
      !_isGenerating &&
      _titleTask == null &&
      _pendingLoads == 0 &&
      !_coordinator.isBackgroundActive &&
      !_modelTestOpen &&
      _activeTool != 'Placement' &&
      _activeTool != 'Lesson';

  /// Called every ten seconds. A model that has answered stays for two quiet
  /// minutes, so a follow-up question does not wait for another load. Loaded
  /// but unused, in the background or with the energy saver on, it goes after
  /// twenty seconds.
  void _releaseModelWhenIdle() {
    final id = _loadedModelId;
    if (id == null || isExternalModel(id) || !_modelIdle) {
      _quietTicks = 0;
      return;
    }
    final keep = _modelAnswered && _inForeground && !_energySaver;
    if (++_quietTicks < (keep ? 12 : 2)) return;
    _quietTicks = 0;
    _loadChain = _loadChain.catchError((Object _) {}).then((_) async {
      if (_loadedModelId != id || !_modelIdle) return;
      _loadedModelId = null;
      try {
        await _runtime.unloadModel();
      } catch (error) {
        debugPrint('Could not unload the model: $error');
      }
      // The next load starts a new conversation and needs the transcript.
      if (_messages.isNotEmpty) _restoreContext = true;
      StartupTrace.mark('model $id released');
    });
  }

  Future<void> _refineTitle(
    LocalLearningStore store,
    String conversationId,
    String prompt,
    String response,
  ) async {
    try {
      final title = (await _runtime.generateTitle(
        prompt: prompt,
        response: response,
      )).trim();
      if (title.isNotEmpty) {
        await store.updateConversationTitle(
          conversationId,
          cleanChatTitle(title),
        );
      }
      await _refreshPastChats();
    } catch (_) {
      // The quick title stays.
    }
  }

  /// Streams one model response. Completes when the stream ends, fails when it
  /// errors, and completes early when [_stopGeneration] is called.
  Future<void> _streamResponse(
    String prompt,
    void Function(String chunk) onChunk, {
    List<String> imagePaths = const [],
  }) {
    final done = Completer<void>();
    _generationDone = done;
    _generationSubscription = _runtime
        .sendMessage(prompt, imagePaths: imagePaths)
        .listen(
          onChunk,
          onError: (Object error, StackTrace stackTrace) {
            if (!done.isCompleted) done.completeError(error, stackTrace);
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    return done.future.whenComplete(() {
      _generationSubscription = null;
      _generationDone = null;
    });
  }

  /// Corrects wrong readings with the dictionary and, when the learner turned
  /// it on, lets the model check its own answer. Any failure keeps the answer.
  Future<String> _checkAnswer(
    LocalLearningStore store,
    String answer,
    int index,
    bool Function() stillShown,
  ) async {
    var checked = answer;
    try {
      if (_checkAnswers) {
        if (mounted && stillShown() && index < _messages.length) {
          setState(() {
            _messages[index] = _messages[index].copyWith(
              activity: AssistantActivity.checking,
            );
          });
        }
        final reply = await _collectResponse(reviewPrompt);
        _nativeContextTokens += _estimateTokens('$reviewPrompt$reply');
        if (!_cancelRequested) checked = reviewedAnswer(checked, reply);
      }
      checked = await fixReadings(checked, store.readingsOf);
    } catch (error) {
      debugPrint('Answer check failed: $error');
    }
    return checked;
  }

  Future<String> _collectResponse(String prompt) async {
    final buffer = StringBuffer();
    await _streamResponse(prompt, buffer.write);
    return buffer.toString();
  }

  void _stopGeneration() {
    if (!_isGenerating) return;
    _cancelRequested = true;
    final subscription = _generationSubscription;
    _generationSubscription = null;
    // Cancelling the stream also cancels the native generation job.
    subscription?.cancel();
    final done = _generationDone;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _syncPromptExpanded() {
    final text = _promptController.text;
    final expanded = text.trim().length > 29 || text.contains('\n');
    if (expanded != _promptExpanded) {
      setState(() => _promptExpanded = expanded);
    }
  }

  /// Rough token estimate: Japanese characters count about one token each,
  /// other text about four characters per token.
  int _estimateTokens(String text) => ContextCompressor.estimateTokens(text);

  /// Wraps [modelPrompt] with the most recent part of this chat so a fresh
  /// native conversation can continue it. [skipLast] leaves out messages that
  /// were just added for the request that is being sent.
  String _promptWithTranscript(String modelPrompt, {int skipLast = 0}) {
    final end = (_messages.length - skipLast).clamp(0, _messages.length);
    return ContextCompressor.buildPromptWithMemory(
      modelPrompt: modelPrompt,
      recentMessages: _messages.sublist(0, end),
      existingSummary: _conversationSummary,
      transcriptBudget: _transcriptTokenBudget,
    );
  }

  /// Folds the turns that no longer fit the recent transcript window into a
  /// short memory summary and marks the spot in the chat. This is plain string
  /// work, so it adds no model call and no noticeable delay. Does nothing when
  /// the summary would not change, so reopening a chat never adds a second
  /// divider for the same turns.
  Future<void> _compactConversation(
    LocalLearningStore store,
    String conversationId,
  ) async {
    final start = ContextCompressor.recentWindowStart(
      _messages,
      budget: _transcriptTokenBudget,
    );
    // Everything before the newest divider was already folded into the stored
    // summary, so only summarize the turns that dropped out of the recent
    // window since then. This also keeps reopening a chat from adding a second
    // divider for the same messages.
    final olderStart =
        _messages.lastIndexWhere((message) => message.isCompactionMarker) + 1;
    if (start <= olderStart) return;
    final summary = ContextCompressor.buildSummary(
      olderMessages: _messages.sublist(olderStart, start),
      existingSummary: _conversationSummary,
    );
    if (summary.trim() == (_conversationSummary ?? '').trim()) return;
    await store.updateConversationSummary(conversationId, summary);
    await store.saveMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: '',
      isCompactionMarker: true,
    );
    if (!mounted || _conversationId != conversationId) return;
    setState(() {
      _conversationSummary = summary;
      _messages.add(
        const ChatMessage(
          role: ChatMessageRole.assistant,
          text: '',
          isCompactionMarker: true,
        ),
      );
    });
  }

  bool _hasUsableActivity(Map<String, dynamic>? payload, String? toolName) =>
      hasUsableActivity(payload, toolName);

  static String get _defaultSystemPrompt =>
      TutorPrompts.system(LearningLanguage.current);

  void _openMenu() {
    Haptics.tap();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _navDirection = -1;
      _showMenu = true;
      _showSettings = false;
      _showStreak = false;
      _modelOpen = false;
    });
    unawaited(_refreshPastChats());
    unawaited(_refreshDueFlashcards());
  }

  void _closeMenu() {
    Haptics.tap();
    unawaited(_refreshStreak());
    setState(() {
      _navDirection = 1;
      _showMenu = false;
      _showSettings = false;
    });
    _maybeShowModelSetupPrompt();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  /// Says in plain words what failed. [template] is a UI key with an `{error}`
  /// placeholder. The technical text waits behind a button.
  void _showProblem(String template, Object error) {
    if (!mounted) return;
    final l10n = context.l10n;
    final problem = describeProblem(error);
    final details = problem.details;
    AppLog.add('$template $error');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 7),
          persist: false,
          content: Text(l10n.t(template, {'error': l10n.t(problem.message)})),
          action: details == null
              ? null
              : SnackBarAction(
                  label: l10n.t('Details'),
                  textColor: context.scheme.onInverseSurface,
                  onPressed: () =>
                      unawaited(showProblemDetails(context, details)),
                ),
        ),
      );
  }

  bool _sendBusy = false;

  /// [suggestion] is sent as it is and leaves a typed draft alone.
  Future<void> _sendPrompt([String? suggestion]) async {
    if (_sendBusy) return;
    _sendBusy = true;
    try {
      await _sendPromptInner(suggestion);
    } finally {
      _sendBusy = false;
      unawaited(_afterChatTurn());
    }
  }

  Future<void> _sendPromptInner(String? suggestion) async {
    final l10n = context.l10n;
    final typed = suggestion ?? _promptController.text.trim();
    final attachments = List<ChatAttachment>.unmodifiable(_pendingAttachments);
    if (typed.isEmpty && attachments.isEmpty) {
      _showMessage(
        l10n.t('Type a question or attach an image for Tutor first.'),
      );
      return;
    }
    if (_isGenerating) {
      _showMessage(l10n.t('Please wait for the current answer to finish.'));
      return;
    }
    // An image alone is a complete message; give the model a useful question.
    final prompt = typed.isEmpty
        ? TutorPrompts.imageQuestion(LearningLanguage.current)
        : typed;
    final imagePaths = attachments
        .map((attachment) => attachment.path)
        .toList(growable: false);
    FocusManager.instance.primaryFocus?.unfocus();
    final toolName = _toolForPrompt(prompt);
    if (toolName != null) Haptics.tool();
    // The chat has priority: stop a lesson that is being prepared. That job
    // replaced the native conversation, so this message brings the transcript.
    await _coordinator.promptSettled();
    if (_coordinator.isBackgroundActive) {
      if (_messages.isNotEmpty) _restoreContext = true;
      unawaited(_coordinator.yieldToChat());
    }
    final store = _store ?? await LocalLearningStore.open();
    _store = store;
    final isFirstMessage = _conversationId == null || _messages.isEmpty;
    final conversationId =
        _conversationId ?? DateTime.now().microsecondsSinceEpoch.toString();
    if (_conversationId == null) {
      _conversationId = conversationId;
      await store.createConversation(conversationId);
      await _refreshPastChats();
    }
    var modelPrompt = _promptForTool(prompt, toolName);
    // The on-device model has a limited context window. When the native
    // conversation gets too long, start a fresh one and replay a memory
    // summary plus the recent transcript instead of letting generation fail.
    final needsSoftReset =
        !_restoreContext &&
        _messages.isNotEmpty &&
        _nativeContextTokens + _estimateTokens(modelPrompt) >
            _contextTokenBudget;
    // Compact before the new message is stored, so the "Compacted Chat" line
    // sits between the older turns and this one, also after reopening the chat.
    final overCompactionThreshold = ContextCompressor.shouldCompress(
      totalTokens: ContextCompressor.estimateTotalTokens(_messages),
    );
    if (needsSoftReset || _restoreContext || overCompactionThreshold) {
      await _compactConversation(store, conversationId);
    }
    await store.saveMessage(
      conversationId: conversationId,
      role: 'user',
      content: typed,
      attachments: attachments,
    );
    unawaited(_recordLearningActivity(Xp.message));
    final assistantMessageIndex = _messages.length + 1;
    final viewRevision = _chatViewRevision;
    if (_restoreContext || needsSoftReset) {
      if (needsSoftReset) {
        try {
          await _runtime.resetConversation();
        } catch (_) {
          // The transcript below still carries the context.
        }
      }
      modelPrompt = _promptWithTranscript(modelPrompt);
      _nativeContextTokens = 0;
    }
    _nativeContextTokens += _estimateTokens(modelPrompt);
    final hiddenStructuredOutput =
        toolName == 'Flashcards' || toolName == 'Quizzes';
    final stream = hiddenStructuredOutput ? null : StreamingTextController();
    setState(() {
      _messages.add(
        ChatMessage(
          role: ChatMessageRole.user,
          text: typed,
          attachments: attachments,
        ),
      );
      _messages.add(
        ChatMessage(
          role: ChatMessageRole.assistant,
          text: '',
          activity: toolName == null
              ? AssistantActivity.thinking
              : AssistantActivity.usingTool,
          toolName: toolName,
          stream: stream,
        ),
      );
      _isGenerating = true;
      _cancelRequested = false;
      _restoreContext = false;
      _pendingAttachments.clear();
    });
    if (suggestion == null) _promptController.clear();
    _syncPromptExpanded();
    final output = StringBuffer();
    var saved = false;
    try {
      // The model may still be warming up (or a title is being generated).
      await _startupLoad.future;
      await _coordinator.yieldToChat();
      await _waitForModelReady();
      _modelAnswered = true;
      final pendingTitle = _titleTask;
      if (pendingTitle != null) await pendingTitle;
      StartupTrace.mark('generation started');
      if (!_cancelRequested) {
        try {
          await _streamResponse(modelPrompt, (chunk) {
            output.write(chunk);
            stream?.add(chunk);
          }, imagePaths: imagePaths);
        } catch (error) {
          // Most likely the context window overflowed, or the model cannot read
          // images. If nothing was produced yet, retry once on a fresh
          // conversation with a trimmed transcript and text only.
          if (output.isNotEmpty || _cancelRequested) rethrow;
          // A wrong key or a missing connection does not get better at once.
          if (error is ExternalApiException &&
              error != ExternalApiException.failed) {
            rethrow;
          }
          debugPrint(
            'Generation failed, retrying on a fresh conversation: $error',
          );
          await _runtime.resetConversation();
          _nativeContextTokens = 0;
          final retryPrompt = _promptWithTranscript(
            _promptForTool(prompt, toolName),
            skipLast: 2,
          );
          await _streamResponse(
            imagePaths.isEmpty
                ? retryPrompt
                : '$retryPrompt\n\n(The learner attached an image, but this model could not read it. Answer from the text and ask for a description if the image matters.)',
            (chunk) {
              output.write(chunk);
              stream?.add(chunk);
            },
          );
        }
      }
      stream?.finish();
      if (stream != null &&
          mounted &&
          _conversationId == conversationId &&
          _chatViewRevision == viewRevision &&
          assistantMessageIndex < _messages.length) {
        // Generation is done; drop the spinner while the last characters fade in.
        setState(() {
          _messages[assistantMessageIndex] = _messages[assistantMessageIndex]
              .copyWith(activity: AssistantActivity.none);
        });
      }

      // Set before the check: a stop during the second pass is not a cancel.
      final reviewing = !_cancelRequested;
      var assistantText = output.toString().trim();
      _nativeContextTokens += _estimateTokens(assistantText);
      if (toolName == null && !_cancelRequested && assistantText.isNotEmpty) {
        assistantText = await _checkAnswer(
          store,
          assistantText,
          assistantMessageIndex,
          () =>
              _conversationId == conversationId &&
              _chatViewRevision == viewRevision,
        );
      }
      String? completedTool;
      String? setId;
      String? actionLabel;
      // Stopping the second pass keeps the answer that is already there.
      final cancelled = _cancelRequested && !reviewing;
      if (cancelled) {
        Haptics.tap();
        if (assistantText.isEmpty || hiddenStructuredOutput) {
          assistantText = l10n.t('Generation stopped.');
        }
      } else if (toolName == 'Flashcards' || toolName == 'Quizzes') {
        var payload = _decodeActivity(output.toString());
        if (!_hasUsableActivity(payload, toolName)) {
          // Small models sometimes return broken JSON. Ask once more.
          try {
            final repaired = await _collectResponse(
              '${_promptForTool(prompt, toolName)}$jsonRepairSuffix',
            );
            payload = _decodeActivity(repaired);
          } catch (_) {
            // Fall through to the friendly error below.
          }
        }
        if (payload != null && toolName == 'Flashcards') {
          final cards = (payload['cards'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList();
          if (cards.isNotEmpty) {
            final title =
                '${payload['title'] ?? _fallbackActivityTitle(prompt)}'.trim();
            setId = await store.saveFlashcardSet(
              conversationId: conversationId,
              title: title,
              cards: cards,
            );
            completedTool = 'Flashcards';
            // Title and size, for the preview card under the message.
            actionLabel =
                '$title\n${l10n.count('{count} card', '{count} cards', cards.length)}';
            assistantText = l10n.t(
              'I created **{title}** with {cards}. You can review them in Flashcards.',
              {
                'title': title,
                'cards': l10n.count(
                  '{count} card',
                  '{count} cards',
                  cards.length,
                ),
              },
            );
          }
        } else if (payload != null && toolName == 'Quizzes') {
          final questions = (payload['questions'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList();
          if (questions.isNotEmpty) {
            final title =
                '${payload['title'] ?? _fallbackActivityTitle(prompt)}'.trim();
            setId = await store.saveQuizSet(
              conversationId: conversationId,
              title: title,
              questions: questions,
            );
            completedTool = 'Quizzes';
            actionLabel =
                '$title\n${l10n.count('{count} question', '{count} questions', questions.length)}';
            assistantText = l10n.t(
              'I created **{title}** with {questions}. You can take it in Quizzes.',
              {
                'title': title,
                'questions': l10n.count(
                  '{count} question',
                  '{count} questions',
                  questions.length,
                ),
              },
            );
          }
        }
        if (completedTool == null) {
          assistantText = l10n.t(
            'I could not turn that into a {tool}. Please try again, for example: “Make 5 flashcards about greetings”.',
            {'tool': l10n.t(toolName!)},
          );
        }
      } else if (toolName == 'Dictionary') {
        completedTool = 'Dictionary';
      }
      if (completedTool != null) Haptics.success();

      if (!cancelled && toolName == null) {
        final payload = _decodeActivity(output.toString());
        if (payload != null &&
            (payload['tool'] == 'updateLearnerProfile' ||
                payload['tool'] == 'learnerProfile' ||
                payload.containsKey('targetGoal') ||
                payload.containsKey('currentLevel') ||
                payload.containsKey('grammarFocus') ||
                payload.containsKey('recurringMistakes'))) {
          final targetGoal = payload['targetGoal']?.toString();
          final currentLevel = payload['currentLevel']?.toString();
          final grammarFocus = payload['grammarFocus']?.toString();
          final recurringMistakes = payload['recurringMistakes']?.toString();
          final merged = _learnerProfile.mergeWith(
            targetGoal: targetGoal,
            currentLevel: currentLevel,
            grammarFocus: grammarFocus,
            recurringMistakes: recurringMistakes,
          );
          if (merged != _learnerProfile) {
            await _saveLearnerProfile(merged);
          }
        }
      }
      await _reloadLearnerProfile();

      await store.saveMessage(
        conversationId: conversationId,
        role: 'assistant',
        content: assistantText,
        toolName: completedTool,
        activitySetId: setId,
        activityLinkLabel: actionLabel,
      );
      saved = true;
      await _refreshPastChats();
      // Let the last characters finish fading in before swapping to the final
      // formatted message.
      if (stream != null) {
        await stream.drained.timeout(
          const Duration(seconds: 10),
          onTimeout: () {},
        );
      }
      if (mounted &&
          _conversationId == conversationId &&
          _chatViewRevision == viewRevision &&
          assistantMessageIndex < _messages.length) {
        setState(() {
          _messages[assistantMessageIndex] = ChatMessage(
            role: ChatMessageRole.assistant,
            text: assistantText,
            toolName: completedTool,
            actionSetId: setId,
            actionLabel: actionLabel,
          );
        });
      }
      if (isFirstMessage) {
        // Quick title now; a model-written title replaces it in the background
        // so the input is never blocked by title generation.
        final quickTitle = _fallbackActivityTitle(prompt);
        await store.updateConversationTitle(
          conversationId,
          cleanChatTitle(quickTitle),
        );
        unawaited(_refreshPastChats());
        late final Future<void> task;
        task = _refineTitle(store, conversationId, prompt, assistantText)
            .whenComplete(() {
              if (identical(_titleTask, task)) _titleTask = null;
              unawaited(_afterChatTurn());
            });
        _titleTask = task;
      }
    } catch (error) {
      Haptics.warning();
      // What was already written stays, in the chat and in its history.
      final partial = hiddenStructuredOutput ? '' : output.toString().trim();
      final note = l10n.t('I could not finish that answer. Please try again.');
      if (mounted &&
          _conversationId == conversationId &&
          _chatViewRevision == viewRevision &&
          assistantMessageIndex < _messages.length) {
        setState(
          () => _messages[assistantMessageIndex] = ChatMessage(
            role: ChatMessageRole.assistant,
            text: partial.isEmpty ? note : '$partial\n\n*$note*',
          ),
        );
      }
      if (partial.isNotEmpty && !saved) {
        try {
          await store.saveMessage(
            conversationId: conversationId,
            role: 'assistant',
            content: partial,
          );
        } catch (_) {
          // The problem below is the one to tell.
        }
      }
      _showProblem('Could not generate a response: {error}', error);
    } finally {
      stream?.finish();
      if (mounted) {
        setState(() {
          _isGenerating = false;
          if (_conversationId == conversationId &&
              _chatViewRevision == viewRevision &&
              assistantMessageIndex < _messages.length) {
            _messages[assistantMessageIndex] = _messages[assistantMessageIndex]
                .copyWith(activity: AssistantActivity.none);
          }
        });
      }
      if (_pendingConversationReset) {
        _pendingConversationReset = false;
        await _runtime.resetConversation();
      }
    }
  }

  String _promptForTool(String prompt, String? toolName) {
    if (toolName == 'Flashcards') {
      return TutorPrompts.flashcards(
        LearningLanguage.current,
        prompt,
        _appLanguageName,
      );
    }
    if (toolName == 'Quizzes') {
      return TutorPrompts.quiz(
        LearningLanguage.current,
        prompt,
        _appLanguageName,
      );
    }
    return prompt +
        chatLanguageReminder([
          for (final message in _messages)
            if (message.role == ChatMessageRole.user) message.text,
          // An image alone comes with an English question the app wrote.
          if (_promptController.text.trim().isNotEmpty) prompt,
        ], _appLanguageName);
  }

  Map<String, dynamic>? _decodeActivity(String response) =>
      decodeJsonObject(response);

  String _fallbackActivityTitle(String prompt) => prompt
      .trim()
      .replaceAll(
        RegExp(r'^(please\s+)?(generate|create|make)\s+', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[.!?]+$'), '')
      .split(' ')
      .take(5)
      .join(' ')
      .trim()
      .replaceFirstMapped(RegExp(r'^.'), (match) => match[0]!.toUpperCase());

  String? _toolForPrompt(String prompt) {
    final lower = prompt.toLowerCase();
    if (lower.contains('flashcard') || lower.contains('flipcard')) {
      return 'Flashcards';
    }
    if (lower.contains('quiz') || lower.contains('quizzes')) return 'Quizzes';
    if (!LearningLanguage.current.isJapanese) return null;
    final includesJapanese = RegExp(
      r'[\u3040-\u30ff\u3400-\u9fff]',
    ).hasMatch(prompt);
    if (includesJapanese ||
        lower.contains('dictionary') ||
        lower.contains('meaning of') ||
        lower.contains('what does') ||
        lower.contains('translate') ||
        lower.contains('definition of') ||
        lower.contains('look up')) {
      return 'Dictionary';
    }
    return null;
  }

  void _toggleModelMenu() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _modelOpen = !_modelOpen);
  }

  Widget _buildActiveTool(BuildContext context, ColorScheme scheme) {
    if (_store == null) {
      return Center(child: CircularProgressIndicator(color: scheme.primary));
    }
    if (_activeTool == 'Dictionary') {
      return DictionaryLibraryScreen(
        key: const ValueKey('dictionary-library'),
        store: _store!,
        onBack: _closeStudyTool,
        onOpenDeck: _openFlashcardsSet,
      );
    }
    if (_activeTool == 'Statistics') {
      return StatisticsScreen(
        key: const ValueKey('statistics'),
        curriculum: _pathCurriculum,
        snapshot: _pathSnapshot,
        onClose: _closeStudyTool,
        store: _store,
      );
    }
    if (_activeTool == 'Kana') {
      return KanaScreen(
        key: ValueKey('kana-screen-$_pathKanaRowId-$_pathKanaScript'),
        store: _store!,
        onBack: _closeStudyTool,
        onRecordActivity: () => unawaited(_recordLearningActivity(Xp.kana)),
        onOpenDictionary: () => _openTool('Dictionary'),
        onOpenDeck: _openFlashcardsSet,
        initialRowId: _pathKanaRowId,
        initialScript: _pathKanaScript,
        onNextLesson:
            _pathKanaNode != null && _pathNodeAfter(_pathKanaNode!) != null
            ? () => unawaited(_continuePathAfterKana(_pathKanaNode!))
            : null,
      );
    }
    if (_activeTool == 'Lesson' &&
        _activeLessonNode != null &&
        _pathCurriculum != null) {
      final attempts = _pathSnapshot?.attempts ?? const <PathLessonAttempt>[];
      final attemptCount = attempts
          .where((attempt) => attempt.lessonId == _activeLessonNode!.id)
          .length;
      return LessonScreen(
        key: ValueKey('lesson-${_activeLessonNode!.id}'),
        node: _activeLessonNode!,
        curriculum: _pathCurriculum!,
        store: _store!,
        onBack: _closeStudyTool,
        onRecordActivity: () {
          // The path itself is refreshed on return, so the finished node can
          // change in front of the learner.
          unawaited(_recordLearningActivity(Xp.lesson));
          unawaited(_lessonRunner?.plan());
        },
        attemptCount: attemptCount,
        wordStats: _pathSnapshot?.wordStats ?? const {},
        progress: _pathSnapshot?.lessons[_activeLessonNode!.id],
      );
    }
    if (_activeTool == 'Placement' &&
        _pathCurriculum != null &&
        !_useQuickPlacement) {
      // Whether a model is installed is only known shortly after the start.
      if (!_modelsChecked && !_startupLoad.isCompleted) {
        return Center(child: CircularProgressIndicator(color: scheme.primary));
      }
      if (_availableModelIds.isNotEmpty) {
        return PlacementChatScreen(
          key: const ValueKey('placement-chat'),
          curriculum: _writtenCurriculum!,
          ask: _askPlacementTutor,
          onCompleted: _finishPlacement,
          onUseQuickTest: () => setState(() => _useQuickPlacement = true),
          onBack: _closeStudyTool,
        );
      }
    }
    if (_activeTool == 'Placement' && _pathCurriculum != null) {
      return PlacementScreen(
        key: const ValueKey('placement'),
        curriculum: _writtenCurriculum!,
        onCompleted: _finishPlacement,
        onBack: _closeStudyTool,
      );
    }
    return StudyLibraryScreen(
      key: ValueKey('study-$_activeTool-$_pendingStudySetId'),
      tool: _activeTool!,
      store: _store!,
      initialSetId: _pendingStudySetId,
      onBack: _closeStudyTool,
    );
  }

  void _togglePanel() {
    Haptics.tap();
    setState(() {
      _panelOpen = !_panelOpen;
      _showSettings = false;
    });
  }

  /// The composer, or on the menu the settings button.
  Widget _buildBottomMorph({
    required bool isMenu,
    bool showModelPicker = true,
  }) => BottomMorph(
    isMenu: isMenu,
    showModelPicker: showModelPicker,
    settingsOpen: _showSettings,
    promptController: _promptController,
    hasMessages: _messages.isNotEmpty,
    onPromptChanged: (_) => _syncPromptExpanded(),
    onPromptTap: () => unawaited(_preloadChatModel()),
    promptExpanded: _promptExpanded,
    modelOpen: _modelOpen,
    selectedModel: _selectedModel,
    models: _modelOptions,
    onToggleFavorite: _toggleFavoriteModel,
    downloadStates: _downloadStates,
    attachments: _pendingAttachments,
    onOpenSettings: () => setState(() => _showSettings = !_showSettings),
    onToggleModel: _toggleModelMenu,
    onSelectModel: _selectModel,
    onDownloadModel: _downloadModel,
    onSend: () => _sendPrompt(),
    isGenerating: _isGenerating,
    onStop: _stopGeneration,
    onAddAttachment: _pickAttachment,
    onRemoveAttachment: _removeAttachment,
  );

  /// One bar for chat, path and streak. It lives above the pages, so it stays
  /// in place while they change below it.
  Widget _buildTopBar(
    bool reduceMotion, {
    required bool menuPage,
    required bool wide,
    required bool cramped,
  }) {
    final visible =
        !_showOnboarding && !menuPage && _activeTool == null && !cramped;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 280);
    return Positioned(
      left: AppTopBar.sideInset,
      right: AppTopBar.sideInset,
      top: AppTopBar.topInset,
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0, -0.5),
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duration,
              curve: Curves.easeOutCubic,
              child: AppTopBar(
                mode: _homeMode,
                onModeChanged: (mode) => unawaited(_setHomeMode(mode)),
                onOpenMenu: wide ? _togglePanel : _openMenu,
                sidebarOpen: wide ? _panelOpen : null,
                onOpenStreak: _openStreak,
                onCloseStreak: _closeStreak,
                streakOpen: _showStreak,
                streakCount: _streakEnabled ? _streakCount : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _statusBarHidden = false;

  /// The status bar takes a third of what a sideways keyboard leaves.
  void _hideStatusBar(bool hidden) {
    if (hidden == _statusBarHidden) return;
    _statusBarHidden = hidden;
    unawaited(
      hidden
          ? SystemChrome.setEnabledSystemUIMode(
              SystemUiMode.manual,
              overlays: const [SystemUiOverlay.bottom],
            )
          : SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    // Asked here: inside the Scaffold the keyboard inset is already used up.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final metrics = shellMetricsFor(
              constraints,
              shortestSide: MediaQuery.sizeOf(context).shortestSide,
            );
            if (metrics == null) {
              // A warm-up frame can report NaN constraints before the view is
              // measured. Render a plain surface for one frame instead of
              // building a NaN-sized tree.
              return ColoredBox(color: scheme.surface);
            }
            final designHeight = metrics.designHeight;
            final wide = metrics.wide;
            // A phone held sideways with the keyboard up: only the chat and its
            // input fit, so the bar and the model picker make way.
            final cramped =
                keyboard &&
                designHeight < ShellMetrics.crampedHeight &&
                _activeTool == null &&
                _homeMode == HomeMode.chat;
            final tight = keyboard && designHeight < ShellMetrics.tightHeight;
            _hideStatusBar(tight);
            // Lessons and the start keep the whole screen for themselves.
            final hasPanel =
                wide &&
                !_showOnboarding &&
                _activeTool != 'Lesson' &&
                _activeTool != 'Placement';
            // On wide screens the menu is the panel, never a page.
            final menuPage = _showMenu && !wide;
            final composerHeight = composerPillHeight(
              expanded: _promptExpanded,
              hasAttachments: _pendingAttachments.isNotEmpty,
              tight: tight,
            );

            final page = SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.fill,
                alignment: Alignment.topLeft,
                child: Container(
                  width: metrics.width,
                  height: designHeight,
                  color: scheme.surface,
                  child: Row(
                    children: [
                      SidePanel(
                        open: hasPanel && _panelOpen && !cramped && !tight,
                        height: designHeight,
                        menu: hasPanel
                            ? MenuScreen(
                                onClose: _togglePanel,
                                pastChats: _pastChats,
                                dueCount: _dueFlashcards,
                                onOpenChat: (id) {
                                  setState(() => _showSettings = false);
                                  _openPastChat(id);
                                },
                                onOpenChats: _openChatHistory,
                                onSelect: (action) {
                                  setState(() => _showSettings = false);
                                  _onMenuAction(action);
                                },
                              )
                            : const SizedBox(),
                        settingsButton: hasPanel
                            ? _buildBottomMorph(isMenu: true)
                            : const SizedBox(),
                      ),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: ShellMetrics.maxPageWidth,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                PageMorph(
                                  direction: _navDirection,
                                  background: scheme.surface,
                                  toEdges: true,
                                  child:
                                      _showOnboarding && _awaitedModel != null
                                      ? ModelDownloadScreen(
                                          key: const ValueKey('model-download'),
                                          modelName: _modelName(_awaitedModel!),
                                          event: _downloadStates[_awaitedModel],
                                          wifiOnly: _wifiEnabled,
                                          onWifiOnlyChanged: (value) {
                                            setState(
                                              () => _wifiEnabled = value,
                                            );
                                            unawaited(
                                              _store?.setSetting(
                                                'wifi_only_downloads',
                                                '$value',
                                              ),
                                            );
                                          },
                                          onRetry: () => unawaited(
                                            _downloadModel(
                                              _awaitedModel!,
                                              announce: false,
                                            ),
                                          ),
                                          onChooseOther: () =>
                                              unawaited(_chooseOtherModel()),
                                        )
                                      : _showOnboarding
                                      ? OnboardingScreen(
                                          key: const ValueKey('onboarding'),
                                          onComplete: _finishOnboarding,
                                          onLearningLanguage: (language) =>
                                              unawaited(_restartInto(language)),
                                          onSkip: _completeOnboarding,
                                          onAbout: (goal, level) => unawaited(
                                            _saveAbout(goal, level),
                                          ),
                                          themeController:
                                              widget.themeController,
                                          onPractice: (goal, points) {
                                            setState(
                                              () => _gamification = points,
                                            );
                                            unawaited(
                                              _store?.setSetting(
                                                'daily_goal',
                                                '$goal',
                                              ),
                                            );
                                            unawaited(
                                              _store?.setSetting(
                                                'gamification',
                                                '$points',
                                              ),
                                            );
                                          },
                                          runMiniBenchmark:
                                              _runtime.runMiniBenchmark,
                                          initialModelId: _selectedModel,
                                          installedModelIds: _installedModelIds,
                                          canSkipModel:
                                              _availableModelIds.isNotEmpty,
                                          startOnModelPage: _backToModelChoice,
                                        )
                                      : menuPage
                                      ? MenuScreen(
                                          key: const ValueKey('menu'),
                                          onClose: _closeMenu,
                                          pastChats: _pastChats,
                                          dueCount: _dueFlashcards,
                                          onOpenChat: _openPastChat,
                                          onOpenChats: _openChatHistory,
                                          onSelect: _onMenuAction,
                                        )
                                      : _activeTool != null
                                      ? _buildActiveTool(context, scheme)
                                      : _homeMode == HomeMode.path
                                      ? _pathCurriculum == null ||
                                                _pathSnapshot == null
                                            ? Center(
                                                child:
                                                    CircularProgressIndicator(
                                                      color: scheme.primary,
                                                    ),
                                              )
                                            : PathScreen(
                                                key: const ValueKey('path'),
                                                curriculum: _pathCurriculum!,
                                                snapshot: _pathSnapshot!,
                                                onStartKana: _startPathKana,
                                                onStartLesson: _startPathLesson,
                                                onStartReview:
                                                    _startAdaptiveReview,
                                                onSkipToUnit: _skipToUnit,
                                                showPersonalizationOff:
                                                    _availableModelIds.isEmpty,
                                                preparingNext:
                                                    _lessonRunner
                                                        ?.isPreparing ??
                                                    false,
                                                preparationOf: (node) =>
                                                    _lessonRunner
                                                        ?.preparationOf(
                                                          node,
                                                          _pathSnapshot!
                                                              .lessons[node.id],
                                                        ) ??
                                                    PathPreparation.none,
                                                onOpenModelPicker:
                                                    _openModelPickerFromPath,
                                              )
                                      : ChatScreen(
                                          key: const ValueKey('chat'),
                                          designHeight: designHeight,
                                          cramped: cramped,
                                          onOpenStudySet: _openStudySet,
                                          // The dictionary is Japanese; other
                                          // courses would link Chinese text.
                                          onLookUp:
                                              LearningLanguage
                                                  .current
                                                  .isJapanese
                                              ? _lookUpWords
                                              : null,
                                          onSuggestion: (text) =>
                                              unawaited(_sendPrompt(text)),
                                          composerHeight: composerHeight,
                                          modelPreparing: _loadingModel,
                                          messages:
                                              List<ChatMessage>.unmodifiable(
                                                _messages,
                                              ),
                                        ),
                                ),
                                if (!_showOnboarding &&
                                    _activeTool == null &&
                                    (_homeMode == HomeMode.chat ||
                                        _homeMode == HomeMode.path))
                                  _HidingBottomBar(
                                    // The path has no chat, so nothing covers its nodes.
                                    // The menu uses the same bar for the settings.
                                    visible:
                                        !_showStreak &&
                                        (menuPage ||
                                            _homeMode == HomeMode.chat),
                                    child: _buildBottomMorph(
                                      isMenu: menuPage,
                                      showModelPicker: !cramped,
                                    ),
                                  ),
                                if (menuPage || wide)
                                  TweenAnimationBuilder<double>(
                                    tween: Tween<double>(
                                      end: _showSettings ? 1 : 0,
                                    ),
                                    duration: reduceMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 380),
                                    curve: _showSettings
                                        ? Curves.easeOutCubic
                                        : Curves.easeInCubic,
                                    builder: (context, progress, child) =>
                                        progress == 0 && wide
                                        // Nothing to hide the page with while closed.
                                        ? const SizedBox.shrink()
                                        : IgnorePointer(
                                            ignoring: progress < 0.01,
                                            child: Opacity(
                                              opacity: progress,
                                              child: ClipRect(
                                                // Open, it covers the page up to the edges.
                                                clipBehavior: progress < 1
                                                    ? Clip.hardEdge
                                                    : Clip.none,
                                                child: Transform.translate(
                                                  offset: Offset(
                                                    0,
                                                    (1 - progress) * 24,
                                                  ),
                                                  child: Transform.scale(
                                                    scale:
                                                        0.94 +
                                                        (0.06 * progress),
                                                    alignment:
                                                        Alignment.bottomCenter,
                                                    child: child,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                    child: RepaintBoundary(
                                      // Over the menu page it is see-through by design.
                                      child: EdgeBackground(
                                        color: wide
                                            ? scheme.surface
                                            : Colors.transparent,
                                        child: SettingsOverlay(
                                          // The button is in the panel.
                                          bottomInset: wide ? 8 : 79,
                                          onModelTest: () =>
                                              unawaited(_openModelTest()),
                                          externalApiEnabled:
                                              _externalApi.enabled,
                                          externalApi: _externalApi,
                                          pathModels: [
                                            for (final model in _modelOptions)
                                              if (model.available) model,
                                          ],
                                          streakEnabled: _streakEnabled,
                                          gamification: _gamification,
                                          onGamificationChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _gamification = value,
                                            );
                                            await _store?.setSetting(
                                              'gamification',
                                              '$value',
                                            );
                                          },
                                          wifiEnabled: _wifiEnabled,
                                          hapticsEnabled: _hapticsEnabled,
                                          systemPrompt: _systemPrompt,
                                          systemPromptCustomized:
                                              _systemPromptCustomized,
                                          installedModels: ModelCatalog.all
                                              .where(
                                                (model) => _installedModelIds
                                                    .contains(model.id),
                                              )
                                              .toList(),
                                          onClose: () => setState(
                                            () => _showSettings = false,
                                          ),
                                          onExternalApiChanged: (value) {
                                            Haptics.select();
                                            unawaited(
                                              _externalApi.setEnabled(value),
                                            );
                                          },
                                          onStreakChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _streakEnabled = value,
                                            );
                                            await _store?.setSetting(
                                              'streak_enabled',
                                              '$value',
                                            );
                                          },
                                          onWifiChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _wifiEnabled = value,
                                            );
                                            await _store?.setSetting(
                                              'wifi_only_downloads',
                                              '$value',
                                            );
                                          },
                                          checkAnswers: _checkAnswers,
                                          onCheckAnswersChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _checkAnswers = value,
                                            );
                                            await _store?.setSetting(
                                              'check_answers',
                                              '$value',
                                            );
                                          },
                                          energySaver: _energySaver,
                                          onEnergySaverChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _energySaver = value,
                                            );
                                            await _store?.setSetting(
                                              'energy_saver',
                                              '$value',
                                            );
                                          },
                                          onHapticsChanged: (value) async {
                                            Haptics.select();
                                            setState(
                                              () => _hapticsEnabled = value,
                                            );
                                            Haptics.enabled = value;
                                            await _store?.setSetting(
                                              'haptics_enabled',
                                              '$value',
                                            );
                                          },
                                          onMessage: _showMessage,
                                          learnerProfile: _learnerProfile,
                                          onSaveLearnerProfile:
                                              _saveLearnerProfile,
                                          selectedTheme:
                                              widget.themeController?.id ??
                                              AppThemeId.sakura,
                                          appearance:
                                              widget
                                                  .themeController
                                                  ?.appearance ??
                                              AppAppearance.system,
                                          selectedLanguage:
                                              widget
                                                  .languageController
                                                  ?.language ??
                                              AppLanguage.system,
                                          onThemeSelected: _selectTheme,
                                          onAppearanceSelected:
                                              _selectAppearance,
                                          onLanguageSelected: _selectLanguage,
                                          onSaveSystemPrompt: _saveSystemPrompt,
                                          onResetSystemPrompt:
                                              _resetSystemPrompt,
                                          onDeleteModel: _deleteModel,
                                          onRestartOnboarding:
                                              _restartOnboarding,
                                          onResetApp: _resetApp,
                                          onBackup: () => unawaited(_backUp()),
                                          onRestore: () =>
                                              unawaited(_restore()),
                                          onResetPath: _resetPathMode,
                                          pathModelId: _pathModelId,
                                          onChoosePathModel: _setPathModel,
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned.fill(
                                  child: BubbleReveal(
                                    origin: AppTopBar.streakBubbleRect,
                                    color: scheme.primary,
                                    child: _showStreak && _store != null
                                        ? StreakScreen(
                                            key: const ValueKey('streak'),
                                            store: _store!,
                                            streakCount: _streakCount,
                                            onClose: _closeStreak,
                                          )
                                        : null,
                                  ),
                                ),
                                _buildTopBar(
                                  reduceMotion,
                                  menuPage: menuPage,
                                  wide: wide,
                                  cramped: cramped || tight,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            // The open page closes first. Pages with steps of their own, such
            // as a lesson or a card session, look after the back button.
            final closable =
                _activeTool == 'Dictionary' || _activeTool == 'Statistics';
            return ScreenEdges(
              // The Scaffold already ends at the keyboard.
              insets:
                  (keyboard ? padding.copyWith(bottom: 0) : padding) /
                  metrics.scale,
              child: TightSpace(
                tight: tight,
                child: PopScope(
                  canPop:
                      _showOnboarding ||
                      !(closable || _showSettings || menuPage || _modelOpen),
                  onPopInvokedWithResult: (didPop, _) {
                    if (didPop || _showOnboarding || _showStreak) return;
                    if (_activeTool != null && !closable) return;
                    if (_showSettings) {
                      Haptics.tap();
                      setState(() => _showSettings = false);
                    } else if (closable) {
                      _closeStudyTool();
                    } else if (menuPage) {
                      _closeMenu();
                    } else if (_modelOpen) {
                      setState(() => _modelOpen = false);
                    }
                  },
                  child: page,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Slides the bottom bar out of the page and back.
class _HidingBottomBar extends StatelessWidget {
  const _HidingBottomBar({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 360);
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          // The bar fills the page, so this is a share of the page height.
          offset: visible ? Offset.zero : const Offset(0, 0.2),
          duration: duration,
          curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: duration,
            curve: Curves.easeInOut,
            child: child,
          ),
        ),
      ),
    );
  }
}
