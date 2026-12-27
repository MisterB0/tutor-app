import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../util/speech_input.dart';

/// The offline speech pack of the language being learned, which saying words
/// back needs. Takes no room where the phone cannot say whether it is there.
class SpeechPackCard extends StatefulWidget {
  const SpeechPackCard({super.key});

  @override
  State<SpeechPackCard> createState() => _SpeechPackCardState();
}

class _SpeechPackCardState extends State<SpeechPackCard>
    with WidgetsBindingObserver {
  final String _language = LearningLanguage.current.speechTag;
  String _status = 'unknown';
  Timer? _poll;

  /// How often Android is still asked after a download was started.
  int _asks = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  /// Android confirms the download in its own window.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check() async {
    final status = await SpeechInput.status(_language);
    if (!mounted) return;
    if (status == 'installed') _asks = 0;
    setState(() => _status = status);
  }

  Future<void> _download() async {
    Haptics.tap();
    if (!await SpeechInput.download(_language) || !mounted) return;
    _poll?.cancel();
    setState(() => _asks = 40);
    _poll = Timer.periodic(const Duration(seconds: 3), (timer) async {
      await _check();
      if (!mounted || _asks <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _asks--);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_status == 'unknown') return const SizedBox.shrink();
    final scheme = context.scheme;
    final l10n = context.l10n;
    final installed = _status == 'installed';
    final loading = !installed && (_asks > 0 || _status == 'pending');
    final canDownload = _status == 'missing' && !loading;
    return Padding(
      padding: const EdgeInsets.only(top: ExpressiveMetrics.spacingM),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubicEmphasized,
        padding: const EdgeInsets.all(ExpressiveMetrics.spacingM),
        decoration: BoxDecoration(
          color: installed
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: installed
              ? ExpressiveMetrics.borderRadiusPill
              : ExpressiveMetrics.borderRadiusXL,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: loading
                  ? CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: scheme.primary,
                    )
                  : Icon(
                      installed ? Icons.check_rounded : Icons.mic_rounded,
                      color: scheme.primary,
                    ),
            ),
            const SizedBox(width: ExpressiveMetrics.spacingM),
            Expanded(
              child: Text(
                l10n.t(switch (_status) {
                  'installed' => 'You can repeat words out loud, even offline.',
                  'unsupported' =>
                    'This phone has no offline speech for this language yet.',
                  _ when loading =>
                    'Android is downloading the speech pack. Try again in a moment.',
                  _ => 'To repeat words out loud, get the speech pack.',
                }),
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (canDownload) ...[
              const SizedBox(width: ExpressiveMetrics.spacingS),
              FilledButton(
                onPressed: () => unawaited(_download()),
                child: Text(l10n.t('Download')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
