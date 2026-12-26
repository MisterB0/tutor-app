# Tutor

## Coming next: 2.0.0

Planned, not built yet:

- **Korean, Spanish and English in full:** their own learning path and dictionary, plus a Hangul trainer for Korean.
- **A system prompt made for each language.**
- **Say it back in every language,** with the speech pack installed during setup.
- **New onboarding** with smooth animations and its own page for the model download.
- **Tablet and landscape layout.**
- **New notifications:** due cards, your streak and your daily goal.
- **XP, levels and badges,** with a switch to turn them off.
- **Polish:** faster, cleaner and easier to use.

## What's new in 1.8

**New in 1.8.19**
- **Kana lessons** start with all characters at a glance and end with writing them yourself. Mistakes come back at the end.
- **Writing** shows what you draw, with an arrow inside the current stroke that bends in the writing direction.
- The path also teaches が, ぱ, しゃ and the other voiced and combined kana.
- The path puts the units that fit your learning goal first.
- A calmer path page. Weekly numbers and past attempts are now under **More > Statistics** in the menu.
- Answers in chat get their readings checked against the dictionary. In Settings, "Check answers twice" adds a second pass by the model.
- Quizzes count for your streak, and due flashcards can be undone.

**Updates from inside the app**
- At start, Tutor checks GitHub for a newer release and offers to install it. Android asks you to confirm each install.

**Faster and friendlier AI**
- Speculative decoding on the Gemma models where the phone supports it, with fallbacks if it does not.
- The tutor now talks like a friend and uses the informal "you".
- **Model Test** in Settings measures speed and writes a JSON report.
- A full storage no longer crashes the app on the CPU.

**Design**
- New themes: Rose, Sunset, Mocha, a pure black **OLED** theme and **Custom** with your own colours.
- Calmer message bubbles and model picker, the settings button also closes the settings.
- Exercises on the learning path look like the quizzes, with springy, responsive layouts.
- Short sounds for right and wrong answers.
- After choosing a model, onboarding waits for the download and shows its progress.
- Settings can export an error log, for reporting crashes.
- A model that got the app closed for lack of memory is not loaded again, and the app offers to delete it.
- The model loads quietly at start. If you write before it is ready, the chat says so.

## What's new in 1.5: Story Mode

Tutor is now two apps in one. Next to the free chat there is a guided **learning path**, and the switch at the top slides between the two.

**Story Mode**
- Short units from hiragana to finding your way, with reviews, 7 kinds of exercises, stars and flashcards for the words you learned. All of it works offline and without an AI model.
- **Lessons made for you:** while you learn, the AI writes new sentences and a dialogue for the next two lessons, based on your interests, your difficulties and the words you get wrong. Every sentence is checked twice. If it is not good enough, the fixed lesson stays, and you can report mistakes.
- **A start that gets to know you:** the tutor finds your starting point in a short chat and reacts to every answer. A quick test is there too.
- Small signs on the path show whether a lesson is planned, being written or ready.

**AI**
- **Bring your own AI (optional):** connect OpenAI, Anthropic, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek or any OpenAI-compatible server. Your key is stored encrypted on the phone.
- **Favorite models:** hold a model to pin it to the top. The model in use is clearly marked.
- **Speaks your language:** the tutor explains in the language you write in and teaches only the language you chose.
- Works with the current Gemma 4 files again, and the stop button really stops the model.

**Design**
- One top bar for everything, morphing transitions, a streak page that grows out of its bubble, a tidier settings page and short error messages with details on request.

> Get it from the [latest release](https://github.com/MisterB0/tutor-app/releases/latest).

A language learning app for Android with an AI tutor that runs on your phone. Japanese is available today, more languages are planned.

No account and no cloud needed. Once the model is downloaded, you can learn offline. An external AI is optional.

## Installation

1. Open the [latest release](https://github.com/MisterB0/tutor-app/releases/latest) on your Android phone and download the `.apk` file.
2. Open the file. If Android asks, allow your browser or file manager to install unknown apps.
3. Start Tutor. The setup checks your device and suggests a model.
4. Download the model (Wi-Fi recommended) and start chatting. If you skip this, Tutor reminds you on the main page that installing a model unlocks chat, quizzes and flashcards, and takes you straight to the model picker.

| Model | Download size | Best for |
| --- | --- | --- |
| Gemma 4 E2B | about 2.5 GB | more devices |
| Gemma 4 E4B | about 3.6 GB | best answers, needs a stronger phone |

## Features

- **Story Mode (Guided Learning Path):** a 2-mode app (Chat | Path) with an S-curve path of short units (Greetings, Self-Introduction, Numbers, Food/Ordering, Everyday Verbs, Places, Family, Time, Weather, Clothes, Hobbies, Health, with Hiragana and Katakana in small steps between them) and two new words per lesson. Has a fixed curriculum and works 100% offline, also without a model. With a Gemma model installed, the next two lessons are prepared in the background with new sentences for your interests and weak words. Every sentence is checked first, and mistakes can be reported. Powered by a unified `PracticeFrame`, `FeedbackBar`, `ResultView`, central `ExpressiveMetrics`, Hepburn Romaji engine (`Romaji`), an icon-only Romaji pill that highlights when active, morph transitions between path, exercises and results, Japanese TTS when picking Japanese answers, word accuracy error stats, failed exercise retry, responsive 320 dp top bar with 48x48 min touch targets, and automatic SM-2 flashcard deck generation per unit.
- **AI tutor chat:** ask about words, grammar and everyday phrases. You can attach images, and search or export past chats. Long chats are compacted automatically: older turns become a short memory summary marked by a "Compacted Chat" divider, so the tutor keeps the context without overflowing the on-device model.
- **Placement & Onboarding:** with a model installed, the tutor gets to know you in a short chat and reacts to every answer. Without one, a quick test finds your starting point.
- **External AI (optional):** connect OpenAI, Anthropic, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek or any OpenAI-compatible address with your own key. Their models appear next to the local ones; hold a model to pin it as a favorite.
- **Flashcards:** spaced repetition (SM-2 style), so cards come back when you need them.
- **Kana trainer:** hiragana and katakana including the voiced and combined characters, in the app's Material 3 Expressive style with animated stroke order, lessons that end with writing, 4-option recognition and listening drills, and a writing session that rates each traced character through SM-2.
- **Quizzes:** practice and review your mistakes with Material 3 Expressive animations, a prompt pinned to the top, Japanese pronunciation when picking Japanese answers, and a "New best score" badge.
- **Dictionary:** offline Japanese-English dictionary (JMdict, downloaded once). Search with kanji, kana, romaji or English, listen to native Japanese pronunciation (TTS), and add words to a deck.
- **Learner profile:** save your goal, level, grammar focus and common mistakes. The tutor uses these notes to tailor its answers.
- **Kanji:** the trainer also teaches about 100 kanji of the first level, with stroke order and writing practice. Lessons and flashcards can show words in kanji with the reading above (漢字 switch). Stroke data from [KanjiVG](https://kanjivg.tagaini.net) (CC BY-SA 3.0).
- **Say it back:** the microphone next to a new word or dialogue line listens once, with the phone's own offline recognition, and shows what it understood.
- **Four languages to learn:** Japanese, English, Spanish or Korean, chosen at the start or under Menu → More. Each keeps its own chats, cards and progress. The learning path, kana, kanji and dictionary are for Japanese.
- **Your own cards:** make sets and add, change or delete single cards. Every speaker button has a slow one next to it.
- **Streaks:** calendar, statistics and a personal goal.
- **Backup:** Settings saves your progress, cards, quizzes and chats to a file you place yourself, also in a cloud drive, and restores it. API keys and models are not in it.
- **Themes:** Sakura, Olive, Sea, Rose, Sunset and Mocha in light and dark, plus OLED black and your own colours.
- **Interface languages:** English, German, Spanish, French, Italian, Portuguese, Russian, Japanese, Korean, Simplified and Traditional Chinese, with every UI string translated.

## Privacy

By default the AI runs on your device, and your chats, cards and progress are stored locally. If you turn on an external AI and use one of its models, your chats, images and lesson requests go to that provider. Your API key is stored encrypted on the phone. An internet connection is needed to download models and the dictionary. At start, the app also asks GitHub whether there is a newer release.

## Roadmap

- [x] Persistent storage for learning progress and learner profile
- [x] Let the AI tutor update your progress and learner profile automatically using dynamic tool calling
- [x] Offline Japanese Text-To-Speech (TTS) pronunciation in dictionary
- [x] Token-based context compression for long chats with a persistent memory summary
- [x] Offline kana trainer (hiragana & katakana) with stroke-order animations, tracing and SM-2
- [x] Learning Path customized to the User's Skill and Knowledge (Story Mode)
- [x] Dual Mode Switcher (Chat Mode | Path Mode) with full offline support and optional AI personalization
- [ ] Korean, Spanish and English with their own learning paths (2.0.0)

## Tech stack

- [Flutter](https://flutter.dev) / Dart
- [LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM) for on-device inference
- Gemma 4 models from the [LiteRT community on Hugging Face](https://huggingface.co/litert-community)
- SQLite (`sqflite`) for local data
- Kotlin platform channels between Flutter and Android
- Designed using principles from Material 3 Expressive (m3.material.io)

## Build from source

You need Flutter (Dart 3.12 or newer) with Android support.

```sh
git clone https://github.com/MisterB0/tutor-app.git
cd tutor-app
flutter pub get
flutter run --release
```

## AI Use Note

The base of the project was written by human. To enhance the quality of new updates Claude is used. The code is still being tested on multiple devices and carefully tested by humans. To keep performance and quality AI is used to enhance code and implement new features.



See [PROJECT_GUIDE.md](PROJECT_GUIDE.md) for what each file does.

## License and attribution

The code is licensed under the [Apache License 2.0](LICENSE).
