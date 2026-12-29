// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';
import 'speech_pack_card.dart';

/// The languages to learn as large tiles; the chosen one takes the primary
/// colour and a squircle shape.
class LearningLanguageList extends StatelessWidget {
  const LearningLanguageList({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final LearningLanguage selected;
  final ValueChanged<LearningLanguage> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final language in LearningLanguage.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              button: true,
              selected: language == selected,
              child: Material(
                color: language == selected
                    ? scheme.primary
                    : scheme.primaryContainer,
                animationDuration: motion,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    language == selected ? 20 : 32,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    Haptics.select();
                    onSelected(language);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            language.nativeName,
                            style: TextStyle(
                              color: language == selected
                                  ? scheme.onPrimary
                                  : scheme.onPrimaryContainer,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (language == selected)
                          Icon(Icons.check_rounded, color: scheme.onPrimary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Asks which language to learn now; null when dismissed.
Future<LearningLanguage?> showLearningLanguageSheet(BuildContext context) =>
    showModalBottomSheet<LearningLanguage>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.t('Language to learn'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.t(
                  'Each language keeps its own chats, cards and progress. Switching restarts the app.',
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              LearningLanguageList(
                selected: LearningLanguage.current,
                onSelected: (language) => Navigator.pop(context, language),
              ),
              const SpeechPackCard(),
            ],
          ),
        ),
      ),
    );
