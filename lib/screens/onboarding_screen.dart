import 'dart:async';

// ignore: deprecated_member_use
import '../study/learning_language.dart';
import '../widgets/learning_language_sheet.dart';
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../ai/model_catalog.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../widgets/reminder_rows.dart';
import '../widgets/speech_packs_card.dart';
import '../path/placement.dart';
import '../util/haptics.dart';
import '../study/progress.dart';
import '../widgets/language_shapes.dart';
import '../widgets/magnetic_slider.dart';
import '../widgets/expressive_components.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.onComplete,
    required this.onLearningLanguage,
    this.onAbout,
    this.onPractice,
    this.themeController,
    required this.onSkip,
    required this.runMiniBenchmark,
    required this.initialModelId,
    required this.installedModelIds,
    this.canSkipModel = false,
    this.startOnModelPage = false,
    super.key,
  });

  final ValueChanged<String> onComplete;

  /// Another language was picked on the first page; the app restarts into it.
  final ValueChanged<LearningLanguage> onLearningLanguage;

  /// What the learner wants and already knows, as they pick it. Empty parts
  /// were not chosen.
  final void Function(String goal, String level)? onAbout;

  /// Daily goal in XP and whether points and badges are shown.
  final void Function(int goal, bool points)? onPractice;

  /// Without one the colour page is left out.
  final ThemeController? themeController;
  final VoidCallback onSkip;
  final Future<DeviceBenchmark> Function() runMiniBenchmark;
  final String initialModelId;
  final Set<String> installedModelIds;

  /// Without a usable model, Skip only jumps to the model page.
  final bool canSkipModel;
  final bool startOnModelPage;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final PageController _controller;
  int _page = 0;
  String? _selectedModelId;
  DeviceBenchmark? _benchmark;
  bool _benchmarking = false;
  bool _manuallySelected = false;
  final _interests = <String>{};
  String _level = '';
  int _goal = defaultDailyGoal;
  bool _points = true;

  @override
  void initState() {
    super.initState();
    _selectedModelId = widget.initialModelId;
    if (widget.startOnModelPage) {
      _page = _modelPage;
      _runBenchmark();
    }
    _controller = PageController(initialPage: _page);
  }

  /// Language, the learner, colours, habit, what is inside and then the model.
  List<Widget Function()> get _pages => [
    _buildLanguageChoice,
    _buildAbout,
    if (widget.themeController case final controller?)
      () => _buildTheme(controller),
    _buildRhythm,
    _buildInside,
    _buildModelRecommendation,
  ];
  int get _modelPage => _pages.length - 1;

  /// The levels as the model reads them, with their UI text.
  static const _levels = {
    'Beginner': 'I am new to it',
    'Some basics': 'I know a little',
    'Conversational': 'I can hold a conversation',
  };

  void _about() => widget.onAbout?.call(_interests.join(', '), _level);

  Widget _title(String text) => Text(
    context.l10n.t(text),
    textAlign: TextAlign.center,
    style: TextStyle(
      color: context.scheme.primary,
      fontSize: 28,
      height: 1.15,
      fontWeight: FontWeight.w800,
    ),
  );

  Widget _scrolling(List<Widget> children) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );

  Widget _buildAbout() => _scrolling([
    _title('What is it for?'),
    const SizedBox(height: 16),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final id in Placement.interestIds)
          FilterChip(
            label: Text(context.l10n.t(Placement.interestKeys[id]!)),
            selected: _interests.contains(id),
            onSelected: (selected) {
              Haptics.select();
              setState(
                () => selected ? _interests.add(id) : _interests.remove(id),
              );
              _about();
            },
          ),
      ],
    ),
    const SizedBox(height: 32),
    _title('How much do you know?'),
    const SizedBox(height: 16),
    for (final MapEntry(:key, :value) in _levels.entries)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ExpressiveTile(
          color: _level == key
              ? context.scheme.primary
              : context.scheme.primaryContainer,
          // The chosen one turns into a squircle, like the languages.
          radius: BorderRadius.circular(_level == key ? 20 : 32),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          selected: _level == key,
          onTap: () {
            setState(() => _level = key);
            _about();
          },
          child: SizedBox(
            width: double.infinity,
            child: Text(
              context.l10n.t(value),
              style: TextStyle(
                color: _level == key
                    ? context.scheme.onPrimary
                    : context.scheme.onPrimaryContainer,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
  ]);

  /// The colours, with a small preview that changes as they are picked.
  Widget _buildTheme(ThemeController controller) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final brightness = Theme.of(context).brightness;
      final still = MediaQuery.disableAnimationsOf(context);
      return _scrolling([
        _title('Make it yours'),
        const SizedBox(height: 20),
        const _ThemePreview(),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 14,
          children: [
            // Own colours need a dialog; they stay in the settings.
            for (final id in AppThemeId.values)
              if (id != AppThemeId.custom)
                Semantics(
                  button: true,
                  selected: controller.id == id,
                  label: context.l10n.t('{name} theme', {'name': id.label}),
                  child: GestureDetector(
                    onTap: () {
                      Haptics.select();
                      unawaited(controller.select(id));
                    },
                    child: AnimatedContainer(
                      duration: still
                          ? Duration.zero
                          : const Duration(milliseconds: 400),
                      curve: Curves.easeOutBack,
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppThemes.palette(id, brightness).primary,
                            AppThemes.palette(id, brightness).accent,
                          ],
                        ),
                        // The chosen one morphs into a squircle and glows.
                        borderRadius: BorderRadius.circular(
                          controller.id == id ? 20 : 32,
                        ),
                        border: Border.all(
                          color: controller.id == id
                              ? context.scheme.onSurface
                              : Colors.transparent,
                          width: 3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppThemes.palette(id, brightness).accent
                                .withValues(
                                  alpha: controller.id == id ? 0.8 : 0,
                                ),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 24),
        SegmentedButton<AppAppearance>(
          showSelectedIcon: false,
          segments: [
            for (final appearance in AppAppearance.values)
              ButtonSegment(
                value: appearance,
                icon: Icon(appearance.icon),
                label: Text(context.l10n.t(appearance.label)),
              ),
          ],
          selected: {controller.appearance},
          onSelectionChanged: (chosen) {
            Haptics.select();
            unawaited(controller.selectAppearance(chosen.first));
          },
        ),
      ]);
    },
  );

  /// Reminder, daily goal and points: what shapes a learning habit.
  Widget _buildRhythm() => _scrolling([
    _title('Your rhythm'),
    const ReminderCard(),
    const SizedBox(height: 24),
    Material(
      color: context.scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            SwitchListTile(
              title: Text(context.l10n.t('Points and badges')),
              value: _points,
              onChanged: (value) {
                Haptics.select();
                setState(() => _points = value);
                widget.onPractice?.call(_goal, _points);
              },
            ),
            if (_points) ...[
              Text(
                context.l10n.t('Daily goal'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: MagneticSlider(
                  semanticLabel: context.l10n.t('Daily goal'),
                  labels: [for (final goal in dailyGoals) '$goal'],
                  index: dailyGoals.indexOf(_goal),
                  onChanged: (index) {
                    setState(() => _goal = dailyGoals[index]);
                    widget.onPractice?.call(_goal, _points);
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    const SpeechPacksCard(),
  ]);

  static const _features = [
    (
      Icons.chat_bubble_outline_rounded,
      'Learn by asking',
      'Ask questions in your own language. Tutor explains words, grammar, and everyday expressions.',
    ),
    (
      Icons.style_rounded,
      'Practice your way',
      'Turn lessons into flashcards and quizzes, then build a learning streak at your own pace.',
    ),
    (
      Icons.phonelink_lock_rounded,
      'Your learning stays yours',
      'Run downloaded AI models on your device and keep learning even when you are offline.',
    ),
  ];

  /// Three cards that slide in one after the other, each with its own corner.
  Widget _buildInside() {
    final scheme = context.scheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final cards = [
      (scheme.primary, scheme.onPrimary),
      (scheme.primaryContainer, scheme.onPrimaryContainer),
      (scheme.secondaryContainer, scheme.onSecondaryContainer),
    ];
    return _scrolling([
      _title('Welcome to Tutor'),
      const SizedBox(height: 20),
      for (final (i, (icon, title, body)) in _features.indexed)
        TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 0 : 1, end: 0),
          duration: Duration(milliseconds: 450 + i * 180),
          curve: Curves.easeOutCubic,
          builder: (context, away, child) => Transform.translate(
            offset: Offset(away * (i.isEven ? -240 : 240), 0),
            child: child,
          ),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: cards[i].$1,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(i == 0 ? 56 : 24),
                topRight: Radius.circular(i == 1 ? 56 : 24),
                bottomLeft: Radius.circular(i == 2 ? 56 : 24),
                bottomRight: const Radius.circular(24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 30, color: cards[i].$2),
                const SizedBox(height: 10),
                Text(
                  context.l10n.t(title),
                  style: TextStyle(
                    color: cards[i].$2,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.t(body),
                  style: TextStyle(color: cards[i].$2, height: 1.4),
                ),
              ],
            ),
          ),
        ),
    ]);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _modelPage) {
      widget.onComplete(_selectedModelId ?? ModelCatalog.gemma4E2b.id);
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _runBenchmark() async {
    if (_benchmarking || _benchmark != null) return;
    setState(() => _benchmarking = true);
    try {
      final result = await widget.runMiniBenchmark();
      if (!mounted) return;
      setState(() {
        _benchmark = result;
        if (!_manuallySelected) _selectedModelId = result.recommendedModelId;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _benchmark = const DeviceBenchmark(
          totalMemoryMb: 0,
          availableMemoryMb: 0,
          processorCount: 1,
          benchmarkMillis: 0,
          recommendedModelId: 'gemma-4-E2B-it',
        );
        if (!_manuallySelected) _selectedModelId = ModelCatalog.gemma4E2b.id;
      });
    } finally {
      if (mounted) setState(() => _benchmarking = false);
    }
  }

  String _modelName(String? id) =>
      ModelCatalog.all.where((model) => model.id == id).firstOrNull?.name ??
      'Gemma 4 E2B';

  String _memoryLabel(BuildContext context, int megabytes) => megabytes <= 0
      ? context.l10n.t('Checking memory…')
      : '${(megabytes / 1024).toStringAsFixed(1)} GB';

  Widget _buildLanguageChoice() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LanguageShapes(),
          const SizedBox(height: 28),
          Text(
            context.l10n.t('What do you want to learn?'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.scheme.primary,
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 24),
          LearningLanguageList(
            selected: LearningLanguage.current,
            onSelected: (language) {
              if (language != LearningLanguage.current) {
                widget.onLearningLanguage(language);
              }
            },
          ),
        ],
      ),
    ),
  );

  Widget _buildModelRecommendation() {
    final benchmark = _benchmark;
    final scheme = context.scheme;
    final recommendedId =
        benchmark?.recommendedModelId ?? ModelCatalog.gemma4E2b.id;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.speed_rounded, size: 48, color: scheme.primary),
            const SizedBox(height: 12),
            Text(
              context.l10n.t('Choose your model'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.primary,
                fontSize: 25,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              _benchmarking
                  ? context.l10n.t('Running a quick device check…')
                  : context.l10n.t(
                      'We checked your device and picked a good fit.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 15,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: benchmark == null || _benchmarking
                  ? Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.l10n.t(
                              'Measuring memory and processor speed',
                            ),
                            style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Wrap(
                      spacing: 12,
                      runSpacing: 7,
                      alignment: WrapAlignment.center,
                      children: [
                        _BenchmarkMetric(
                          label: context.l10n.t('Memory'),
                          value: _memoryLabel(context, benchmark.totalMemoryMb),
                        ),
                        _BenchmarkMetric(
                          label: context.l10n.t('Available'),
                          value: _memoryLabel(
                            context,
                            benchmark.availableMemoryMb,
                          ),
                        ),
                        _BenchmarkMetric(
                          label: context.l10n.t('CPU check'),
                          value: '${benchmark.benchmarkMillis} ms',
                        ),
                        _BenchmarkMetric(
                          label: context.l10n.t('Cores'),
                          value: '${benchmark.processorCount}',
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            for (final model in ModelCatalog.all)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: _ModelChoiceCard(
                  model: model,
                  selected: _selectedModelId == model.id,
                  recommended: recommendedId == model.id,
                  installed: widget.installedModelIds.contains(model.id),
                  onTap: () => setState(() {
                    _selectedModelId = model.id;
                    _manuallySelected = true;
                  }),
                ),
              ),
            // 8 GB phones report about 7.5 GB.
            if (_selectedModelId == ModelCatalog.gemma4E4b.id &&
                (benchmark?.totalMemoryMb ?? 0) > 0 &&
                benchmark!.totalMemoryMb < 9216)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  context.l10n.t(
                    'This model needs a lot of memory. On this phone the app may crash.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error, fontSize: 12),
                ),
              ),
            const SizedBox(height: 2),
            Text(
              context.l10n.t('You can change this later in the model menu.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _page == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      unawaited(
        _controller.previousPage(
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        ),
      );
    },
    child: _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final recommendationPage = _page == _modelPage;
    final scheme = context.scheme;
    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        child: Column(
          children: [
            Visibility.maintain(
              visible: widget.canSkipModel || !recommendationPage,
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: widget.canSkipModel
                      ? widget.onSkip
                      : () => _controller.animateToPage(
                          _modelPage,
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                        ),
                  child: Text(
                    context.l10n.t('Skip'),
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _modelPage + 1,
                onPageChanged: (index) {
                  setState(() => _page = index);
                  if (index == _modelPage) _runBenchmark();
                },
                itemBuilder: (context, index) => _pages[index](),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _modelPage + 1,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: index == _page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: index == _page
                        ? scheme.primary
                        : scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  onPressed: _benchmarking && recommendationPage ? null : _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    recommendationPage
                        ? (_benchmarking
                              ? context.l10n.t('Checking your device…')
                              : widget.installedModelIds.contains(
                                  _selectedModelId,
                                )
                              ? context.l10n.t('Use {name}', {
                                  'name': _modelName(_selectedModelId),
                                })
                              : context.l10n.t('Download & start learning'))
                        : context.l10n.t('Continue'),
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small piece of the app in the colours that are chosen right now.
class _ThemePreview extends StatelessWidget {
  const _ThemePreview();

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final accent = context.x.accent;
    Widget pill(double width, Color color, {double height = 30}) =>
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(height / 2),
          ),
        );
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.x.tile,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            pill(double.infinity, scheme.secondary),
            const SizedBox(height: 14),
            Row(
              children: [
                // A path node with its light.
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: accent, blurRadius: 20, spreadRadius: 2),
                    ],
                  ),
                  child: Icon(Icons.menu_book_rounded, color: scheme.onPrimary),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      pill(150, scheme.primaryContainer, height: 18),
                      const SizedBox(height: 8),
                      pill(100, accent, height: 18),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: pill(120, scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _BenchmarkMetric extends StatelessWidget {
  const _BenchmarkMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: scheme.onPrimaryContainer,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: scheme.onPrimaryContainer.withValues(alpha: 0.72),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _ModelChoiceCard extends StatelessWidget {
  const _ModelChoiceCard({
    required this.model,
    required this.selected,
    required this.recommended,
    required this.installed,
    required this.onTap,
  });

  final ModelDescriptor model;
  final bool selected;
  final bool recommended;
  final bool installed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final sizeGb = model.approximateSizeBytes / (1024 * 1024 * 1024);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? scheme.primary
                : scheme.primary.withValues(alpha: 0.18),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: scheme.primary,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          model.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (recommended)
                        Text(
                          context.l10n.t('RECOMMENDED'),
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.l10n.t(
                      installed
                          ? '{size} GB download · Downloaded'
                          : '{size} GB download · Download required',
                      {'size': sizeGb.toStringAsFixed(1)},
                    ),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
