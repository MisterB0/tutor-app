import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/speech_input.dart';

/// The offline speech packs of all learning languages, fetched without being
/// asked for while onboarding. Android confirms each one, so they are
/// requested one at a time. Takes no room where the phone cannot say which
/// packs it has.
class SpeechPacksCard extends StatefulWidget {
  const SpeechPacksCard({super.key});

  @override
  State<SpeechPacksCard> createState() => _SpeechPacksCardState();
}

class _SpeechPacksCardState extends State<SpeechPacksCard> {
  /// The one being learned comes first.
  final _languages = [
    LearningLanguage.current,
    for (final language in LearningLanguage.values)
      if (language != LearningLanguage.current) language,
  ];
  final _status = <LearningLanguage, String>{};
  final _asked = <LearningLanguage>{};
  Timer? _poll;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_step());
    _poll = Timer.periodic(const Duration(seconds: 3), (timer) {
      // Two minutes; what is still coming then arrives without this page.
      if (++_ticks >= 40) timer.cancel();
      unawaited(_step());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  bool _asking = false;

  Future<void> _step() async {
    if (_asking) return;
    _asking = true;
    for (final language in _languages) {
      final status = await SpeechInput.status(language.speechTag);
      if (!mounted) return;
      setState(() => _status[language] = status);
    }
    // Android's confirmation window pauses the app; wait until it is closed.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      for (final language in _languages) {
        if (_status[language] == 'missing' && _asked.add(language)) {
          await SpeechInput.download(language.speechTag);
          break;
        }
      }
    }
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final language in _languages)
        if (!const [null, 'unknown', 'unsupported'].contains(_status[language]))
          language,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    final scheme = context.scheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: ExpressiveMetrics.spacingM),
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingM),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: ExpressiveMetrics.borderRadiusXL,
      ),
      child: Column(
        children: [
          Text(
            context.l10n.t('Speech packs for saying words back'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingS),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: ExpressiveMetrics.spacingS,
            runSpacing: ExpressiveMetrics.spacingS,
            children: [
              for (final language in shown)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubicEmphasized,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _status[language] == 'installed'
                        ? scheme.secondaryContainer
                        : scheme.surface,
                    // A pill once it is there.
                    borderRadius: BorderRadius.circular(
                      _status[language] == 'installed' ? 20 : 10,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: _status[language] == 'installed'
                            ? Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: scheme.primary,
                              )
                            : CircularProgressIndicator(
                                strokeWidth: 2,
                                color: scheme.primary,
                              ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        language.nativeName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
