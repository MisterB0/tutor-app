/// The languages Tutor teaches. Each one has its own database, so chats, cards
/// and progress stay apart. A new language is one more entry here.
enum LearningLanguage {
  japanese(
    'ja',
    '日本語',
    'Japanese',
    'ja-JP',
    '学んでみよう！',
    // The Japanese prompts are written out in `tutor_prompts.dart`.
    '',
  ),
  english(
    'en',
    'English',
    'English',
    'en-US',
    'Let’s learn!',
    'Point out irregular forms. Say how a word is pronounced only when the spelling misleads, and name British and American differences when they matter.',
  ),
  spanish(
    'es',
    'Español',
    'Spanish',
    'es-ES',
    '¡A aprender!',
    'Give nouns with their article and verbs with their infinitive. Say when a word or form is used only in Spain or only in Latin America.',
  ),
  korean(
    'ko',
    '한국어',
    'Korean',
    'ko-KR',
    '배워 보자!',
    'Write Korean in Hangul and add Revised Romanization only when it helps. Explain particles and the speech level, polite or casual, of what you teach.',
  );

  const LearningLanguage(
    this.code,
    this.nativeName,
    this.englishName,
    this.speechTag,
    this.greeting,
    this.teachingNotes,
  );

  final String code;
  final String nativeName;
  final String englishName;

  /// For the phone's voice and speech recognition.
  final String speechTag;

  /// The invitation on the empty chat, in the language itself.
  final String greeting;

  /// What a tutor of this language should watch for.
  final String teachingNotes;

  /// The path, kana and kanji trainer and dictionary exist for Japanese only.
  bool get isJapanese => this == japanese;

  /// The language of this app start; switching restarts the app.
  static LearningLanguage current = japanese;

  static LearningLanguage fromCode(String? code) => values.firstWhere(
    (language) => language.code == code,
    orElse: () => japanese,
  );
}
