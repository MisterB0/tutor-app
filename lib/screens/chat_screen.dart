import 'dart:math' as math;
import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../study/learning_language.dart';
import '../chat/chat_message.dart';
import '../chat/japanese_links.dart';
import '../chat/streaming_text_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../widgets/edge_bleed.dart';
import '../widgets/expressive_components.dart';
import '../widgets/streaming_markdown_text.dart';
import '../widgets/slow_hint.dart';
import '../widgets/tight_space.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.designHeight,
    required this.onOpenStudySet,
    required this.messages,
    this.composerHeight = 66,
    this.cramped = false,
    this.modelPreparing = false,
    this.onLookUp,
    this.onSuggestion,
    super.key,
  });

  final double designHeight;
  final void Function(String toolName, String setId) onOpenStudySet;
  final List<ChatMessage> messages;

  /// Called with the Japanese text the learner tapped in an answer.
  final ValueChanged<String>? onLookUp;

  /// Sends the idea offered while the chat is empty.
  final ValueChanged<String>? onSuggestion;

  /// Height of the prompt composer, so the message list can keep clear of it.
  final double composerHeight;

  /// Too little height for the top bar and the model picker.
  final bool cramped;

  /// True while the model loads: a waiting answer says so.
  final bool modelPreparing;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  /// Room below the message list for the model picker above the input.
  double get _underList => TightSpace.of(context)
      ? 10
      : widget.cramped
      ? 26
      : 79;

  final ScrollController _scrollController = ScrollController();
  StreamingTextController? _listenedStream;
  bool _follow = true;
  bool _scrollQueued = false;

  @override
  void initState() {
    super.initState();
    _syncStream();
    _queueScroll(animate: false);
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncStream();
    if (oldWidget.messages.length != widget.messages.length) {
      _follow = true;
      _queueScroll(animate: true);
    } else if (_follow &&
        widget.messages.isNotEmpty &&
        oldWidget.messages.last.text != widget.messages.last.text) {
      _queueScroll(animate: false);
    }
  }

  /// Follows the stream of the newest message so the view scrolls while the
  /// text fades in, without rebuilding the whole shell for every token.
  void _syncStream() {
    final active = widget.messages.isEmpty ? null : widget.messages.last.stream;
    if (identical(active, _listenedStream)) return;
    _listenedStream?.removeListener(_onStreamTick);
    _listenedStream = active;
    _listenedStream?.addListener(_onStreamTick);
  }

  void _onStreamTick() {
    if (_follow) _queueScroll(animate: false);
  }

  void _queueScroll({required bool animate}) {
    if (_scrollQueued) return;
    _scrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollQueued = false;
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      // Never fight the user: no automatic scrolling while a finger is on the
      // list, while it is flinging, or after the user scrolled away.
      if (!animate &&
          (!_follow || position.userScrollDirection != ScrollDirection.idle)) {
        return;
      }
      final target = position.maxScrollExtent;
      if (animate) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _setFollow(bool value) {
    if (_follow == value) return;
    _follow = value;
    // Notifications can arrive during layout; rebuild afterwards in that case.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  /// The keyboard or a turned phone changes the room: stay at the newest line.
  bool _onResize(ScrollMetricsNotification notification) {
    if (_follow && notification.metrics.extentAfter > 0) {
      _queueScroll(animate: false);
    }
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _setFollow(false); // the moment the user touches the list
    } else if (notification is UserScrollNotification &&
        notification.direction != ScrollDirection.idle) {
      _setFollow(false);
    } else if (notification is ScrollEndNotification &&
        notification.metrics.extentAfter < 24) {
      _setFollow(true); // back at the bottom: follow the stream again
    }
    return false;
  }

  @override
  void dispose() {
    _listenedStream?.removeListener(_onStreamTick);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Where the page is short (held sideways) the greeting moves up, clear of
    // the suggestion above the composer.
    final greetingTop = math.max(
      64.0,
      math.min(
        widget.designHeight * 0.418,
        widget.designHeight - widget.composerHeight - 200,
      ),
    );
    final scheme = context.scheme;

    return Stack(
      // The page runs on beyond its own size.
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        if (widget.messages.isEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: greetingTop,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  LearningLanguage.current.greeting,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  context.l10n.t('Let’s learn!'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )
        else
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOutCubic,
            left: 0,
            right: 0,
            top: -ScreenEdges.of(context).top,
            bottom: widget.composerHeight + _underList,
            child: NotificationListener<Notification>(
              onNotification: (notification) => switch (notification) {
                ScrollNotification() => _onScroll(notification),
                ScrollMetricsNotification() => _onResize(notification),
                _ => false,
              },
              child: ListView.builder(
                controller: _scrollController,
                scrollCacheExtent: const ScrollCacheExtent.pixels(800),
                padding: EdgeInsets.fromLTRB(
                  20,
                  (widget.cramped ? 12 : 74) + ScreenEdges.of(context).top,
                  20,
                  8,
                ),
                itemCount: widget.messages.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _MessageView(
                    onLookUp: widget.onLookUp,
                    message: widget.messages[index],
                    modelPreparing: widget.modelPreparing,
                    onOpenStudySet: widget.onOpenStudySet,
                  ),
                ),
              ),
            ),
          ),
        if (widget.messages.isNotEmpty && !widget.cramped) const EdgeTopFade(),
        // Hidden while typing: the learner already knows what to ask.
        if (widget.messages.isEmpty &&
            widget.onSuggestion != null &&
            !widget.cramped &&
            MediaQuery.viewInsetsOf(context).bottom == 0)
          Positioned(
            left: 18,
            right: 18,
            bottom: widget.composerHeight + _underList + 2,
            child: Material(
              type: MaterialType.transparency,
              child: _Suggestion(onSuggestion: widget.onSuggestion!),
            ),
          ),
        if (widget.messages.isNotEmpty)
          AnimatedPositioned(
            // The list is clipped just above the composer. This scrim fades the
            // clipped text into the background so the edge does not look hard.
            // Its opaque tail runs a little past the clip, so the transition
            // lands on plain background instead of over the last text row.
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOutCubic,
            left: 0,
            right: 0,
            bottom: widget.composerHeight + _underList - 10,
            height: 54,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.surface.withValues(alpha: 0),
                      scheme.surface.withValues(alpha: 0),
                      scheme.surface,
                      scheme.surface,
                    ],
                    stops: const [0, 0.33, 0.89, 1],
                  ),
                ),
              ),
            ),
          ),
        if (widget.messages.isNotEmpty &&
            widget.messages.last.stream != null &&
            !_follow)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOutCubic,
            right: 24,
            bottom: widget.composerHeight + _underList + 8,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _setFollow(true);
                _queueScroll(animate: true);
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.arrow_downward_rounded,
                    color: scheme.onPrimary,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One idea for a learner who does not know what to ask. It changes every few
/// seconds, so there is something new without a wall of buttons.
class _Suggestion extends StatefulWidget {
  const _Suggestion({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  State<_Suggestion> createState() => _SuggestionState();
}

class _SuggestionState extends State<_Suggestion> {
  static const List<(IconData, String)> _ideas = [
    (Icons.person_outline_rounded, 'Teach me how to introduce myself.'),
    (Icons.waving_hand_outlined, 'Teach me everyday greetings.'),
    (Icons.restaurant_rounded, 'Teach me how to order food.'),
    (Icons.pin_outlined, 'Teach me how to count.'),
  ];

  late final Timer _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => setState(() => _index = (_index + 1) % _ideas.length),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final (icon, idea) = _ideas[_index];
    final text = context.l10n.t(idea);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 350),
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        child: InkWell(
          key: ValueKey(idea),
          borderRadius: BorderRadius.circular(16),
          onTap: () => widget.onSuggestion(text),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: scheme.onSurfaceVariant),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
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
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.message,
    required this.onOpenStudySet,
    this.onLookUp,
    this.modelPreparing = false,
  });

  final ValueChanged<String>? onLookUp;
  final bool modelPreparing;

  final ChatMessage message;
  final void Function(String toolName, String setId) onOpenStudySet;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    if (message.isCompactionMarker) {
      return const _CompactionDividerView();
    }
    if (message.role == ChatMessageRole.user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (message.attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final attachment in message.attachments)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.file(
                          File(attachment.path),
                          width: 128,
                          height: 128,
                          fit: BoxFit.cover,
                          semanticLabel: attachment.name,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                width: 128,
                                height: 128,
                                color: scheme.secondary.withValues(alpha: 0.35),
                                child: Icon(
                                  Icons.broken_image_rounded,
                                  size: 28,
                                  color: scheme.onSecondary,
                                ),
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            if (message.text.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 292),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: const BorderRadius.all(Radius.circular(18)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Text(
                      message.text,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 16,
                        height: 1.15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final active = message.activity != AssistantActivity.none;
    final toolTitle = message.toolName == null
        ? null
        : context.l10n.t(
            active ? 'Tutor is generating {tool}' : 'Tutor generated {tool}',
            {'tool': context.l10n.t(message.toolName!)},
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (active)
          _ActivityRow(
            label: modelPreparing
                ? context.l10n.t('The model is still being prepared...')
                : message.activity == AssistantActivity.thinking
                ? context.l10n.t('Tutor is thinking...')
                : message.activity == AssistantActivity.checking
                ? context.l10n.t('Checking the answer...')
                : '$toolTitle...',
            thinking: message.activity != AssistantActivity.usingTool,
          )
        else if (toolTitle != null)
          _ActivityRow(label: toolTitle, thinking: false, completedTool: true),
        if (active && message.text.isEmpty) const SlowHint(),
        if (message.stream != null)
          Padding(
            padding: EdgeInsets.only(top: active || toolTitle != null ? 10 : 0),
            child: RepaintBoundary(
              child: StreamingMarkdownText(controller: message.stream!),
            ),
          )
        else if (message.text.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: active || toolTitle != null ? 10 : 0),
            child: MarkdownBody(
              data: onLookUp == null
                  ? message.text
                  : linkJapanese(message.text),
              selectable: true,
              onTapLink: (text, href, title) {
                if (href != null && href.startsWith('ja:')) {
                  onLookUp?.call(Uri.decodeComponent(href.substring(3)));
                }
              },
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                  .copyWith(
                    p: TextStyle(
                      color: scheme.primary,
                      fontSize: 16,
                      height: 1.18,
                      fontWeight: FontWeight.w600,
                    ),
                    h1: TextStyle(
                      color: scheme.primary,
                      fontSize: 23,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                    h2: TextStyle(
                      color: scheme.primary,
                      fontSize: 20,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                    h3: TextStyle(
                      color: scheme.primary,
                      fontSize: 18,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                    a: TextStyle(
                      color: scheme.primary,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dotted,
                    ),
                    strong: const TextStyle(fontWeight: FontWeight.w800),
                    em: const TextStyle(fontStyle: FontStyle.italic),
                    listBullet: TextStyle(
                      color: scheme.primary,
                      fontSize: 16,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                    ),
                    code: TextStyle(
                      color: scheme.onSurface,
                      backgroundColor: scheme.primary.withValues(alpha: 0.12),
                    ),
                    h1Padding: const EdgeInsets.only(top: 9, bottom: 4),
                    h2Padding: const EdgeInsets.only(top: 9, bottom: 4),
                    h3Padding: const EdgeInsets.only(top: 8, bottom: 3),
                    pPadding: const EdgeInsets.only(bottom: 4),
                    listIndent: 20,
                    blockSpacing: 4,
                  ),
            ),
          ),
        if (message.actionSetId != null && message.toolName != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _SetPreview(
              toolName: message.toolName!,
              label: message.actionLabel,
              onTap: () =>
                  onOpenStudySet(message.toolName!, message.actionSetId!),
            ),
          ),
      ],
    );
  }
}

/// A look into the quiz or flashcard set a reply made; a tap opens it.
class _SetPreview extends StatelessWidget {
  const _SetPreview({
    required this.toolName,
    required this.label,
    required this.onTap,
  });

  final String toolName;

  /// The set's title and, on a second line, its size. Older chats saved only
  /// the text of a button here.
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final [name, ...size] = (label ?? l10n.t('Open set')).split('\n');
    final quiz = toolName == 'Quizzes';
    return ExpressiveTile(
      // Greyish in every theme, so it reads as an attachment, not a reply.
      color: Color.alphaBlend(
        scheme.onSurface.withValues(alpha: 0.07),
        scheme.surface,
      ),
      radius: ExpressiveMetrics.borderRadiusXL,
      padding: const EdgeInsets.all(ExpressiveMetrics.spacingL),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t(quiz ? 'Quiz' : 'Flashcards'),
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 24,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (size.isNotEmpty)
                  Text(
                    size.first,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: ExpressiveMetrics.spacingM),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: ExpressiveMetrics.borderRadiusM,
            ),
            child: Icon(
              quiz ? Icons.play_arrow_rounded : Icons.style_rounded,
              color: scheme.onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.label,
    required this.thinking,
    this.completedTool = false,
  });

  final String label;
  final bool thinking;
  final bool completedTool;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final icon = thinking
        ? SizedBox(
            width: 25,
            height: 25,
            child: CircularProgressIndicator(
              strokeWidth: 4,
              strokeCap: StrokeCap.round,
              color: scheme.primary,
              backgroundColor: scheme.primary.withValues(alpha: 0.18),
            ),
          )
        : Icon(
            completedTool ? Icons.link_rounded : Icons.school_rounded,
            size: completedTool ? 22 : 21,
            color: scheme.primary,
          );
    return Row(
      children: [
        SizedBox(width: 25, height: 25, child: Center(child: icon)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.primary,
              fontSize: 16,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactionDividerView extends StatelessWidget {
  const _CompactionDividerView();

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.compress_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    context.l10n.t('Compacted Chat'),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}
