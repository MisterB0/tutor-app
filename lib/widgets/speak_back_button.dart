import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../util/haptics.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../util/speech_input.dart';

/// Says [text] back: listens once and tells the learner what was understood.
/// Practice only, so nothing is scored.
class SpeakBackButton extends StatefulWidget {
  const SpeakBackButton(this.text, {this.language, super.key});

  final String text;

  /// Defaults to the language being learned.
  final String? language;

  @override
  State<SpeakBackButton> createState() => _SpeakBackButtonState();
}

class _SpeakBackButtonState extends State<SpeakBackButton> {
  bool _listening = false;

  String get _language => widget.language ?? LearningLanguage.current.speechTag;

  Future<void> _listen() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Haptics.tap();
    setState(() => _listening = true);
    String message;
    var missingPack = false;
    try {
      final heard = await SpeechInput.listen(_language);
      message = heard.isEmpty
          ? l10n.t('I did not hear anything. Try again.')
          : SpeechInput.matches(widget.text, heard)
          ? l10n.t('Sounds right!')
          : l10n.t('I heard: {text}', {'text': heard.first});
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
    setState(() => _listening = false);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(seconds: missingPack ? 10 : 4),
          persist: false,
          action: missingPack
              ? SnackBarAction(
                  label: l10n.t('Download'),
                  onPressed: () => unawaited(_download(messenger, l10n)),
                )
              : null,
        ),
      );
  }

  Future<void> _download(
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
  ) async {
    final started = await SpeechInput.download(_language);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.t(
            started
                ? 'Android is downloading the speech pack. Try again in a moment.'
                : 'Add the language in the voice input settings of your phone.',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      // A light around the button says the phone is listening.
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: context.x.accent.withValues(alpha: _listening ? 0.9 : 0),
            blurRadius: 18,
            spreadRadius: 3,
          ),
        ],
      ),
      child: IconButton(
        onPressed: _listening ? null : () => unawaited(_listen()),
        tooltip: context.l10n.t('Repeat it'),
        // The shape morphs to a filled squircle while the phone listens.
        style: IconButton.styleFrom(
          fixedSize: const Size(40, 40),
          backgroundColor: scheme.secondaryContainer,
          disabledBackgroundColor: scheme.primary,
          disabledForegroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_listening ? 12 : 20),
          ),
        ),
        icon: const Icon(Icons.mic_rounded, size: 20),
      ),
    );
  }
}
