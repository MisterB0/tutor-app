import 'chat_attachment.dart';
import 'streaming_text_controller.dart';

enum ChatMessageRole { user, assistant }

enum AssistantActivity { none, thinking, usingTool, checking }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.activity = AssistantActivity.none,
    this.toolName,
    this.actionSetId,
    this.actionLabel,
    this.attachments = const [],
    this.isCompactionMarker = false,
    this.stream,
  });

  final ChatMessageRole role;
  final String text;
  final AssistantActivity activity;
  final String? toolName;
  final String? actionSetId;
  final String? actionLabel;

  /// Images the learner attached to this message.
  final List<ChatAttachment> attachments;

  /// Whether this message is a system compaction marker line.
  final bool isCompactionMarker;

  /// Set while the answer is still being streamed and faded in. The chat shows
  /// this animated text instead of [text] until the message is replaced by its
  /// final version.
  final StreamingTextController? stream;

  ChatMessage copyWith({
    String? text,
    AssistantActivity? activity,
    String? toolName,
    String? actionSetId,
    String? actionLabel,
    List<ChatAttachment>? attachments,
    bool? isCompactionMarker,
  }) => ChatMessage(
    role: role,
    text: text ?? this.text,
    activity: activity ?? this.activity,
    toolName: toolName ?? this.toolName,
    actionSetId: actionSetId ?? this.actionSetId,
    actionLabel: actionLabel ?? this.actionLabel,
    attachments: attachments ?? this.attachments,
    isCompactionMarker: isCompactionMarker ?? this.isCompactionMarker,
    stream: stream,
  );
}
