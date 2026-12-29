/// The system prompt [base] with what the app knows about the learner after it.
/// The learner's own text always stays whole; [context] is cut when both
/// together are more than the model side accepts.
String withContext(String base, String context, {int limit = 12000}) {
  final room = limit - base.length;
  if (context.length <= room) return '$base$context';
  if (room <= 0) return base;
  final line = context.lastIndexOf('\n', room);
  return line <= 0 ? base : '$base${context.substring(0, line)}';
}
