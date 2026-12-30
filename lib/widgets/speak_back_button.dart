import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../util/haptics.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../study/spoken_match.dart';
import '../util/speech_input.dart';

/// Says [text] back: listens once and tells the learner what was understood.
/// Practice only, so nothing is scored.
class SpeakBackButton extends StatelessWidget {
  const SpeakBackButton(
    this.text, {
    this.language,
    this.size = 40,
    super.key,
  });

  final String text;

  /// Defaults to the language being learned.
  final String? language;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: () {
        Haptics.tap();
        unawaited(
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: SpeakBackPanel(
                  text,
                  language ?? LearningLanguage.current.speechTag,
                  autoListen: true,
                ),
              ),
            ),
          ),
        );
      },
      tooltip: context.l10n.t('Repeat it'),
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        backgroundColor: scheme.secondaryContainer,
      ),
      icon: Icon(Icons.mic_rounded, size: size / 2),
    );
  }
}

/// The word large, a microphone with light around it and what was understood.
class SpeakBackPanel extends StatefulWidget {
  const SpeakBackPanel(
    this.text,
    this.language, {
    this.autoListen = false,
    this.onTried,
    super.key,
  });

  final String text;
  final String language;

  /// Listens as soon as it appears.
  final bool autoListen;

  /// Called after every try, whether something was understood or not.
  final VoidCallback? onTried;

  @override
  State<SpeakBackPanel> createState() => _SpeakBackPanelState();
}

class _SpeakBackPanelState extends State<SpeakBackPanel> {
  bool _listening = false;

  /// Tapped a second time: the answer is on its way.
  bool _checking = false;
  SpokenMatch? _match;
  bool _missingPack = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (!widget.autoListen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_listen()));
  }

  @override
  void dispose() {
    if (_listening) unawaited(SpeechInput.cancel());
    super.dispose();
  }

  void _tapped() {
    if (_checking) return;
    Haptics.tap();
    if (!_listening) {
      unawaited(_listen());
      return;
    }
    setState(() => _checking = true);
    unawaited(SpeechInput.finish());
  }

  Future<void> _listen() async {
    if (_listening || !mounted) return;
    final l10n = context.l10n;
    setState(() {
      _listening = true;
      _match = null;
      _missingPack = false;
      _message = null;
    });
    SpokenMatch? match;
    var missingPack = false;
    String message;
    try {
      final heard = await SpeechInput.listen(widget.language);
      match = SpokenMatch.of(widget.text, heard);
      message = switch (match?.verdict) {
        null => l10n.t('I did not hear anything. Try again.'),
        SpokenVerdict.right => l10n.t('Sounds right!'),
        SpokenVerdict.almost => l10n.t('Almost right! I heard: {text}', {
          'text': match!.heard,
        }),
        // The phone's first guess is the most likely one.
        SpokenVerdict.different => l10n.t('I heard: {text}', {
          'text': heard.first,
        }),
      };
    } on PlatformException catch (error) {
      missingPack = error.code == 'language';
      message = l10n.t(switch (error.code) {
        'nothing' => 'I did not hear anything. Try again.',
        'denied' => 'Allow the microphone to repeat words.',
        'language' => 'This phone has no offline speech for this language yet.',
        'network' => 'Speech recognition needs the internet on this phone.',
        _ => 'Speech recognition does not work on this phone.',
      });
    } on MissingPluginException {
      message = l10n.t('Speech recognition does not work on this phone.');
    }
    if (!mounted) return;
    if (match?.verdict == SpokenVerdict.right) Haptics.select();
    setState(() {
      _listening = false;
      _checking = false;
      _match = match;
      _missingPack = missingPack;
      _message = message;
    });
    widget.onTried?.call();
  }

  Future<void> _download() async {
    final l10n = context.l10n;
    final started = await SpeechInput.download(widget.language);
    if (!mounted) return;
    setState(() {
      _missingPack = false;
      _message = l10n.t(
        started
            ? 'Android is downloading the speech pack. Try again in a moment.'
            : 'Add the language in the voice input settings of your phone.',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 500);
    final verdict = _match?.verdict;
    final right = verdict == SpokenVerdict.right;
    final almost = verdict == SpokenVerdict.almost;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The card turns green and round when the word was understood. When it
        // was close, the part that sounded different is marked.
        AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutBack,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          decoration: BoxDecoration(
            color: right ? context.x.knowContainer : scheme.primaryContainer,
            borderRadius: BorderRadius.circular(
              right
                  ? 90
                  : almost
                  ? 60
                  : 36,
            ),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                // Underlined too, so colour is not the only sign.
                for (final (index, char) in widget.text.split('').indexed)
                  TextSpan(
                    text: char,
                    style: almost && _match!.off.contains(index)
                        ? TextStyle(
                            color: context.x.practice,
                            decoration: TextDecoration.underline,
                            decorationColor: context.x.practice,
                          )
                        : null,
                  ),
              ],
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              // Sentences need less size than a single word.
              fontSize: widget.text.length > 8 ? 30 : 56,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _message ??
                (_checking
                    ? l10n.t('Checking the answer...')
                    : _listening
                    ? l10n.t('I am listening. Tap when you are done.')
                    : ''),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        if (_missingPack)
          TextButton(
            onPressed: () => unawaited(_download()),
            child: Text(l10n.t('Download')),
          ),
        const SizedBox(height: 44),
        SizedBox.square(
          dimension: 88,
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                left: -44,
                top: -44,
                right: -44,
                bottom: -44,
                child: _RecordingLight(active: _listening && !_checking),
              ),
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  // A circle at rest, a squircle while the phone listens.
                  borderRadius: BorderRadius.circular(_listening ? 28 : 44),
                ),
                child: IconButton(
                  onPressed: _checking ? null : _tapped,
                  tooltip: l10n.t(_listening ? 'Check' : 'Repeat it'),
                  color: scheme.onPrimary,
                  disabledColor: scheme.onPrimary,
                  iconSize: 36,
                  icon: Icon(
                    _listening ? Icons.check_rounded : Icons.mic_rounded,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Two colours that circle behind the microphone while it records. Plain
/// gradients instead of blurred shadows, so turning them costs little.
class _RecordingLight extends StatefulWidget {
  const _RecordingLight({required this.active});

  final bool active;

  @override
  State<_RecordingLight> createState() => _RecordingLightState();
}

class _RecordingLightState extends State<_RecordingLight>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  void _sync() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_RecordingLight old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedOpacity(
      opacity: widget.active ? 1 : 0,
      duration: const Duration(milliseconds: 400),
      child: RepaintBoundary(
        child: RotationTransition(
          turns: _turn,
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final (color, side) in [
                (context.scheme.secondary, -0.3),
                (context.x.accent, 0.3),
              ])
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(side, 0),
                      radius: 0.35,
                      colors: [
                        color,
                        color.withValues(alpha: 0.75),
                        color.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
