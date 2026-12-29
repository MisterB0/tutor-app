// ignore: deprecated_member_use
import '../study/learning_language.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/chat_title.dart';
import '../util/haptics.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/figma_asset.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({
    required this.onClose,
    required this.onSelect,
    required this.pastChats,
    required this.onOpenChat,
    this.onOpenChats,
    this.dueCount = 0,
    super.key,
  });

  final VoidCallback onClose;
  final ValueChanged<String> onSelect;
  final List<Map<String, Object?>> pastChats;
  final ValueChanged<String> onOpenChat;

  /// Opens the full searchable chat history.
  final VoidCallback? onOpenChats;

  /// New or overdue flashcards, shown next to "Flashcards".
  final int dueCount;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  bool _moreOpen = false;

  void _toggleMore() => setState(() => _moreOpen = !_moreOpen);

  @override
  Widget build(BuildContext context) {
    final MenuScreen(
      :onClose,
      :onSelect,
      :pastChats,
      :onOpenChat,
      :onOpenChats,
      :dueCount,
    ) = widget;
    final motion = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 320);
    // The letter trainer exists for Japanese and, as Hangul, for Korean.
    final japanese = LearningLanguage.current.isJapanese;
    final korean = LearningLanguage.current == LearningLanguage.korean;
    final up = japanese || korean ? 0.0 : 38.0;
    // Everything below "More" makes room for the entries that fold out.
    final shift = _moreOpen ? 76.0 : 0.0;
    Widget moving({
      required double top,
      double? left,
      double? right,
      required Widget child,
    }) => AnimatedPositioned(
      duration: motion,
      curve: Curves.easeInOutCubicEmphasized,
      top: top + shift - up,
      left: left,
      right: right,
      child: child,
    );
    final scheme = context.scheme;
    final l10n = context.l10n;
    final openChats = onOpenChats ?? () {};
    final page = Stack(
      fit: StackFit.expand,
      children: [
        PageTitleBar(
          title: l10n.t('Menu'),
          closeLabel: l10n.t('Close'),
          centerTitle: false,
          onClose: onClose,
        ),
        _MenuAction(
          top: 60,
          icon: 'assets/icons/chat_alt_add.svg',
          iconWidth: 29,
          label: l10n.t('New Chat'),
          onTap: () => onSelect('new_chat'),
        ),
        _MenuAction(
          top: 98,
          icon: 'assets/icons/book_open_alt.svg',
          iconWidth: 24,
          label: l10n.t('Dictionary'),
          onTap: () => onSelect('dictionary'),
        ),
        if (japanese || korean)
          _MenuAction(
            top: 136,
            iconWidget: Text(
              korean ? '한' : 'あ',
              style: TextStyle(
                color: scheme.primary,
                fontSize: 21,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            label: l10n.t(korean ? 'Hangul' : 'Kana & Kanji'),
            onTap: () => onSelect('kana'),
          ),
        _MenuAction(
          top: 174 - up,
          icon: 'assets/icons/order.svg',
          iconWidth: 26,
          label: l10n.t('Flashcards'),
          trailing: dueCount > 0
              ? _DueBadge(l10n.t('{count} due', {'count': dueCount}))
              : null,
          onTap: () => onSelect('flashcards'),
        ),
        Positioned(
          left: 25,
          top: 213 - up,
          child: GestureDetector(
            onTap: () {
              Haptics.select();
              onSelect('quizzes');
            },
            child: Text(
              '?!',
              style: TextStyle(
                color: scheme.primary,
                fontSize: 24,
                height: 29 / 24,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        Positioned(
          left: 56,
          top: 215 - up,
          child: _MenuLabel(
            l10n.t('Quizzes'),
            onTap: () => onSelect('quizzes'),
          ),
        ),
        Positioned(
          left: 23,
          top: 257 - up,
          child: GestureDetector(
            onTap: () {
              Haptics.select();
              _toggleMore();
            },
            child: Row(
              children: [
                FigmaAsset(
                  'assets/icons/ellipse.svg',
                  width: 5,
                  height: 5,
                  color: scheme.primary,
                ),
                const SizedBox(width: 3),
                FigmaAsset(
                  'assets/icons/ellipse.svg',
                  width: 5,
                  height: 5,
                  color: scheme.primary,
                ),
                const SizedBox(width: 3),
                FigmaAsset(
                  'assets/icons/ellipse_alt.svg',
                  width: 5,
                  height: 5,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 56,
          top: 250 - up,
          child: _MenuLabel(l10n.t('More'), onTap: _toggleMore),
        ),
        Positioned(
          left: 23,
          top: 288 - up,
          child: IgnorePointer(
            ignoring: !_moreOpen,
            child: ExcludeSemantics(
              excluding: !_moreOpen,
              child: AnimatedSlide(
                duration: motion,
                curve: Curves.easeInOutCubicEmphasized,
                offset: _moreOpen ? Offset.zero : const Offset(0, -0.5),
                child: AnimatedOpacity(
                  duration: motion,
                  opacity: _moreOpen ? 1 : 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Haptics.select();
                      onSelect('statistics');
                    },
                    child: Row(
                      children: [
                        Icon(
                          Icons.bar_chart_rounded,
                          size: 24,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 9),
                        _MenuText(l10n.t('Statistics')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 23,
          top: 326 - up,
          child: IgnorePointer(
            ignoring: !_moreOpen,
            child: ExcludeSemantics(
              excluding: !_moreOpen,
              child: AnimatedOpacity(
                duration: motion,
                opacity: _moreOpen ? 1 : 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptics.select();
                    onSelect('learning_language');
                  },
                  child: Row(
                    children: [
                      Icon(
                        Icons.translate_rounded,
                        size: 24,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 9),
                      _MenuText(l10n.t('Language to learn')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        moving(
          left: 23,
          top: 288,
          child: _MenuLabel(
            l10n.t('Past Chats'),
            onTap: openChats,
            color: scheme.onSurfaceVariant,
            fontSize: 15,
            height: 18 / 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        moving(
          right: 18,
          top: 282,
          child: Tooltip(
            message: l10n.t('Search chats'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Haptics.select();
                openChats();
              },
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  Icons.search_rounded,
                  size: 22,
                  color: scheme.primary,
                ),
              ),
            ),
          ),
        ),
        if (pastChats.isEmpty)
          moving(
            left: 23,
            top: 318,
            child: Text(
              l10n.t('No past chats yet'),
              style: TextStyle(
                color: scheme.primary,
                fontSize: 17,
                height: 1.3,
              ),
            ),
          )
        else
          for (var i = 0; i < pastChats.length && i < 6; i++)
            moving(
              left: 23,
              right: 18,
              top: 318 + (i * 32),
              child: _MenuLabel(
                // Older chats may still carry a long generated title.
                cleanChatTitle('${pastChats[i]['title'] ?? ''}'),
                onTap: () => onOpenChat('${pastChats[i]['id']}'),
              ),
            ),
      ],
    );
    // Every row has its fixed place, which larger text would leave.
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: page);
  }
}

class _MenuAction extends StatelessWidget {
  const _MenuAction({
    required this.top,
    this.icon,
    this.iconWidget,
    this.iconWidth = 24,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final double top;
  final String? icon;
  final Widget? iconWidget;
  final double iconWidth;
  final String label;
  final VoidCallback onTap;

  /// Sits at the right edge of the page; the label gives way to it.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return Positioned(
      left: 21,
      right: trailing == null ? null : AppTopBar.sideInset,
      // The whole step between two rows, so large text has room.
      top: top - 4.5,
      height: 38,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.select();
          onTap();
        },
        child: Row(
          children: [
            SizedBox(
              width: 29,
              child: Align(
                alignment: Alignment.centerLeft,
                child:
                    iconWidget ??
                    (icon != null
                        ? FigmaAsset(
                            icon!,
                            width: iconWidth,
                            height: iconWidth,
                            color: context.scheme.primary,
                          )
                        : const SizedBox.shrink()),
              ),
            ),
            const SizedBox(width: 6),
            if (trailing == null)
              _MenuText(label)
            else ...[
              Expanded(child: _MenuText(label)),
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel(
    this.label, {
    required this.onTap,
    this.color,
    this.fontSize = 20,
    this.height = 24 / 20,
    this.fontWeight = FontWeight.w500,
  });

  final String label;
  final VoidCallback onTap;
  final Color? color;
  final double fontSize;
  final double height;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Haptics.select();
        onTap();
      },
      child: _MenuText(
        label,
        color: color,
        fontSize: fontSize,
        height: height,
        fontWeight: fontWeight,
      ),
    );
  }
}

class _MenuText extends StatelessWidget {
  const _MenuText(
    this.label, {
    this.color,
    this.fontSize = 20,
    this.height = 24 / 20,
    this.fontWeight = FontWeight.w500,
  });

  final String label;
  final Color? color;
  final double fontSize;
  final double height;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color ?? context.scheme.primary,
        fontSize: fontSize,
        height: height,
        fontWeight: fontWeight,
      ),
    );
  }
}

class _DueBadge extends StatelessWidget {
  const _DueBadge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: scheme.onPrimary,
            fontSize: 12,
            height: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
