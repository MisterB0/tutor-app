import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Appears under a waiting answer that takes long, so the learner knows the
/// app is still at work. Takes no room before that.
class SlowHint extends StatefulWidget {
  const SlowHint({super.key});

  static const delay = Duration(seconds: 12);

  @override
  State<SlowHint> createState() => _SlowHintState();
}

class _SlowHintState extends State<SlowHint> {
  late final Timer _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SlowHint.delay, () => setState(() => _slow = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_slow) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: Semantics(
        liveRegion: true,
        child: Text(
          context.l10n.t(
            'Tutor is taking longer than usual, but is still working.',
          ),
          style: TextStyle(
            color: context.scheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
