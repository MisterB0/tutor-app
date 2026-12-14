// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/chat_title.dart';
import '../util/haptics.dart';
import '../widgets/figma_asset.dart';

class MenuScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final openChats = onOpenChats ?? () {};
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 17,
          top: 8,
          width: 368,
          height: 38,
          child: _MenuHeader(onClose: onClose),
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
        _MenuAction(
          top: 136,
          iconWidget: Text(
            'あ',
            style: TextStyle(
              color: scheme.primary,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          label: l10n.t('Kana Trainer'),
          onTap: () => onSelect('kana'),
        ),
        _MenuAction(
          top: 174,
          icon: 'assets/icons/order.svg',
          iconWidth: 26,
          label: l10n.t('Flashcards'),
          onTap: () => onSelect('flashcards'),
        ),
        if (dueCount > 0)
          Positioned(
            left: 185,
            top: 177,
            child: GestureDetector(
              onTap: () {
                Haptics.select();
                onSelect('flashcards');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l10n.t('{count} due', {'count': dueCount}),
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 12,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 25,
          top: 213,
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
          top: 215,
          child: _MenuLabel(
            l10n.t('Quizzes'),
            onTap: () => onSelect('quizzes'),
          ),
        ),
        Positioned(
          left: 23,
          top: 257,
          child: GestureDetector(
            onTap: () {
              Haptics.select();
              onSelect('more');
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
          top: 250,
          child: _MenuLabel(l10n.t('More'), onTap: () => onSelect('more')),
        ),
        Positioned(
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
        Positioned(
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
          Positioned(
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
            Positioned(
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
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.secondary,
        borderRadius: const BorderRadius.all(Radius.circular(45)),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 10,
            top: 0,
            bottom: 0,
            child: Center(
              child: Text(
                context.l10n.t('Menu'),
                style: TextStyle(
                  color: scheme.onSecondary,
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Positioned(
            right: 6,
            top: 5,
            width: 24,
            height: 24,
            child: GestureDetector(
              onTap: () {
                Haptics.tap();
                onClose();
              },
              child: Transform.rotate(
                angle: 0.7853981634,
                child: FigmaAsset(
                  'assets/icons/add_round.svg',
                  width: 24,
                  height: 24,
                  color: scheme.onSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
  });

  final double top;
  final String? icon;
  final Widget? iconWidget;
  final double iconWidth;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 21,
      top: top,
      height: 29,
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
                child: iconWidget ??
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
            _MenuText(label),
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
