import 'dart:ui';

// ignore: deprecated_member_use
import '../study/learning_language.dart';
import '../widgets/learning_language_sheet.dart';
import 'package:flutter/material.dart';

import '../ai/local_model_runtime.dart';
import '../ai/model_catalog.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../widgets/reminder_rows.dart';
import '../widgets/speech_pack_card.dart';
import '../path/placement.dart';
import '../util/haptics.dart';
import '../widgets/expressive_components.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.onComplete,
    required this.onLearningLanguage,
    this.onAbout,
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

  /// Language, the learner, the slides, practice setup and then the model.
  static int get _setupPage => _slides.length + 2;
  static int get _modelPage => _setupPage + 1;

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

  Widget _buildSetup() => _scrolling([
    _title('Set up your practice'),
    const ReminderCard(),
    const SpeechPackCard(),
  ]);

  /// The shape behind a slide's icon. It morphs into the next one and turns
  /// while the pages are swiped; the icon stays upright.
  Widget _hero(IconData icon) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) {
      const radii = [54.0, 89.0, 28.0, 64.0];
      final still = MediaQuery.disableAnimationsOf(context);
      final page = _controller.hasClients && _controller.page != null
          ? _controller.page!
          : _page.toDouble();
      final at = (page - 2).clamp(0.0, radii.length - 1.0);
      final from = at.floor();
      final radius = lerpDouble(
        radii[from],
        radii[at.ceil()],
        still ? 0 : at - from,
      )!;
      final turn = still ? 0.0 : (page - page.round()) * 1.2;
      return Transform.rotate(
        angle: turn,
        child: Container(
          width: 178,
          height: 178,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.scheme.primaryContainer,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Transform.rotate(angle: -turn, child: child),
        ),
      );
    },
    child: Icon(icon, size: 82, color: context.scheme.primary),
  );

  static const _slides = <({IconData icon, String title, String body})>[
    (
      icon: Icons.auto_awesome_rounded,
      title: 'Welcome to Tutor',
      body:
          'Your personal space to learn a language, one useful step at a time.',
    ),
    (
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Learn by asking',
      body:
          'Ask questions in your own language. Tutor explains words, grammar, and everyday expressions.',
    ),
    (
      icon: Icons.style_rounded,
      title: 'Practice your way',
      body:
          'Turn lessons into flashcards and quizzes, then build a learning streak at your own pace.',
    ),
    (
      icon: Icons.phonelink_lock_rounded,
      title: 'Your learning stays yours',
      body:
          'Run downloaded AI models on your device and keep learning even when you are offline.',
    ),
  ];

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
  Widget build(BuildContext context) {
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
                itemBuilder: (context, index) {
                  if (index == _modelPage) {
                    return _buildModelRecommendation();
                  }
                  if (index == 0) return _buildLanguageChoice();
                  if (index == 1) return _buildAbout();
                  if (index == _setupPage) return _buildSetup();
                  final slide = _slides[index - 2];
                  // Scrolls on small screens, centred otherwise.
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 34),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _hero(slide.icon),
                          const SizedBox(height: 42),
                          Text(
                            context.l10n.t(slide.title),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: scheme.primary,
                              fontSize: 28,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            context.l10n.t(slide.body),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 17,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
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
