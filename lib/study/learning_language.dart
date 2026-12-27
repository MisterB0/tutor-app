/// The languages Tutor teaches. Each one has its own database, so chats, cards
/// and progress stay apart. A new language is one more entry here.
enum LearningLanguage {
  japanese('ja', '日本語', 'Japanese', 'ja-JP', '学んでみよう！'),
  english('en', 'English', 'English', 'en-US', 'Let’s learn!'),
  spanish('es', 'Español', 'Spanish', 'es-ES', '¡A aprender!'),
  korean('ko', '한국어', 'Korean', 'ko-KR', '배워 보자!');

  const LearningLanguage(
    this.code,
    this.nativeName,
    this.englishName,
    this.speechTag,
    this.greeting,
  );

  final String code;
  final String nativeName;
  final String englishName;

  /// For the phone's voice and speech recognition.
  final String speechTag;

  /// The invitation on the empty chat, in the language itself.
  final String greeting;

  /// The path, kana and kanji trainer and dictionary exist for Japanese only.
  bool get isJapanese => this == japanese;

  /// The language of this app start; switching restarts the app.
  static LearningLanguage current = japanese;

  static LearningLanguage fromCode(String? code) => values.firstWhere(
    (language) => language.code == code,
    orElse: () => japanese,
  );
}
