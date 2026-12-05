import 'dart:convert';

/// An image the learner attached to a chat message.
///
/// The file is copied into the app's private storage when it is picked, so the
/// path stays valid after the gallery app closes.
class ChatAttachment {
  const ChatAttachment({required this.path, required this.name});

  final String path;
  final String name;

  Map<String, Object?> toJson() => {'path': path, 'name': name};

  static ChatAttachment? fromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['path'];
    if (path is! String || path.isEmpty) return null;
    final name = json['name'];
    return ChatAttachment(
      path: path,
      name: name is String && name.isNotEmpty ? name : path.split('/').last,
    );
  }

  /// Reads the JSON column of a stored message, tolerating old or broken rows.
  static List<ChatAttachment> listFromJson(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map(ChatAttachment.fromJson)
          .whereType<ChatAttachment>()
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  static String? encodeList(List<ChatAttachment> attachments) {
    if (attachments.isEmpty) return null;
    return jsonEncode(
      attachments.map((attachment) => attachment.toJson()).toList(),
    );
  }
}
