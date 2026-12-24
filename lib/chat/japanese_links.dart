/// Turns the Japanese in a markdown answer into `ja:` links, so a tap can look
/// the words up. Code, existing links and URLs stay as they are.
String linkJapanese(String markdown) => markdown.replaceAllMapped(_parts, (m) {
  final run = m[1];
  return run == null ? m[0]! : '[$run](ja:${Uri.encodeComponent(run)})';
});

final RegExp _parts = RegExp(
  r'```[\s\S]*?(?:```|$)|`[^`\n]*`|!?\[[^\]\n]*\]\([^)\n]*\)|https?://\S+|'
  r'([\u3041-\u309f\u30a1-\u30fa\u30fc-\u30ff\u3400-\u9fff々]+)',
);
