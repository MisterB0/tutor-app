import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/share_text.dart';
import '../l10n/app_localizations.dart';
import '../util/chat_title.dart';
import '../util/haptics.dart';

/// Searchable chat history with per-chat export and delete actions.
class ChatHistorySheet extends StatefulWidget {
  const ChatHistorySheet({
    required this.loadChats,
    required this.loadMessages,
    required this.deleteChat,
    required this.onOpen,
    required this.onDeleted,
    required this.onMessage,
    super.key,
  });

  final Future<List<Map<String, Object?>>> Function(String query) loadChats;
  final Future<List<Map<String, Object?>>> Function(String conversationId)
  loadMessages;
  final Future<void> Function(String conversationId) deleteChat;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onDeleted;
  final ValueChanged<String> onMessage;

  @override
  State<ChatHistorySheet> createState() => _ChatHistorySheetState();
}

class _ChatHistorySheetState extends State<ChatHistorySheet> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, Object?>> _chats = const [];
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner && mounted) setState(() => _loading = true);
    try {
      final chats = await widget.loadChats(_query);
      if (mounted) setState(() => _chats = chats);
    } catch (_) {
      if (mounted) setState(() => _chats = const []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String value) {
    _query = value;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), _load);
  }

  Future<void> _deleteChat(Map<String, Object?> chat) async {
    final id = '${chat['id']}';
    final title = cleanChatTitle('${chat['title'] ?? ''}');
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.t('Delete “{title}”?', {'title': title})),
        content: Text(
          l10n.t('This removes the chat and its messages from this device.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.t('Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.t('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.deleteChat(id);
      Haptics.warning();
      widget.onDeleted(id);
      widget.onMessage(l10n.t('Chat deleted.'));
      await _load(showSpinner: false);
    } catch (error) {
      widget.onMessage(
        l10n.t('Could not delete this chat: {error}', {'error': error}),
      );
    }
  }

  Future<void> _exportChat(Map<String, Object?> chat) async {
    final id = '${chat['id']}';
    final title = cleanChatTitle('${chat['title'] ?? ''}');
    final l10n = context.l10n;
    try {
      final messages = await widget.loadMessages(id);
      final buffer = StringBuffer()
        ..writeln('# $title')
        ..writeln();
      for (final message in messages) {
        final text = '${message['content'] ?? ''}'.trim();
        if (text.isEmpty) continue;
        final role = message['role'] == 'user' ? l10n.t('You') : 'Tutor';
        buffer
          ..writeln('**$role:** $text')
          ..writeln();
      }
      final shared = await ShareText.share(
        title: title,
        text: buffer.toString(),
      );
      if (!shared) widget.onMessage(l10n.t('Chat copied to clipboard.'));
      Haptics.success();
    } catch (error) {
      widget.onMessage(
        l10n.t('Could not export this chat: {error}', {'error': error}),
      );
    }
  }

  String _formatDate(Object? value) {
    final millis = (value as num?)?.toInt();
    if (millis == null) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(millis);
    final now = DateTime.now();
    final time =
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return time;
    }
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    // On a phone held sideways the keyboard leaves room for little more than
    // the search field and a few results.
    final media = MediaQuery.of(context);
    final room =
        media.size.height - media.viewInsets.bottom - media.padding.top;
    final tight = room < 300;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        height: math.min(media.size.height * 0.78, room),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              SizedBox(height: tight ? 4 : 10),
              if (tight)
                const SizedBox.shrink()
              else
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              if (tight)
                const SizedBox.shrink()
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.t('Chats'),
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.t('Cancel'),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: l10n.t('Search chats'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.t('Cancel'),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                            icon: const Icon(Icons.clear_rounded),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: scheme.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(color: scheme.primary),
                      )
                    : _chats.isEmpty
                    ? _EmptyChats(
                        message: _query.isEmpty
                            ? l10n.t('No chats yet')
                            : l10n.t('No chats found'),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          8,
                          0,
                          8,
                          20 + MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: _chats.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          indent: 64,
                          endIndent: 16,
                          color: scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                        itemBuilder: (context, index) {
                          final chat = _chats[index];
                          final title = cleanChatTitle(
                            '${chat['title'] ?? ''}',
                          );
                          return Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              contentPadding: const EdgeInsets.only(
                                left: 16,
                                right: 4,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: scheme.primary.withValues(
                                  alpha: 0.12,
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 20,
                                  color: scheme.primary,
                                ),
                              ),
                              title: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(_formatDate(chat['updated_at'])),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: l10n.t('Export chat'),
                                    onPressed: () => _exportChat(chat),
                                    icon: const Icon(Icons.ios_share_rounded),
                                  ),
                                  IconButton(
                                    tooltip: l10n.t('Delete chat'),
                                    onPressed: () => _deleteChat(chat),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: scheme.error,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => widget.onOpen('${chat['id']}'),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.forum_outlined,
            size: 46,
            color: scheme.primary.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
