# Tutor

A language learning app for Android with an AI tutor that runs entirely on your phone. Japanese is available today, more languages are planned.

No account and no cloud AI. Once the model is downloaded, you can learn offline.

## Installation

1. Open the [latest release](https://github.com/MisterB0/tutor-app/releases/latest) on your Android phone and download the `.apk` file.
2. Open the file. If Android asks, allow your browser or file manager to install unknown apps.
3. Start Tutor. The setup checks your device and suggests a model.
4. Download the model (Wi-Fi recommended) and start chatting. If you skip this, Tutor reminds you on the main page that installing a model unlocks chat, quizzes and flashcards, and takes you straight to the model picker.

| Model | Download size | Best for |
| --- | --- | --- |
| Gemma 4 E2B | about 2.5 GB | more devices |
| Gemma 4 E4B | about 3.6 GB | best answers, needs a stronger phone |

<!--
## Screenshots
Add your images to docs/screenshots/ and remove this comment.

<p>
  <img src="docs/screenshots/chat.png" width="24%" alt="Chat">
  <img src="docs/screenshots/flashcards.png" width="24%" alt="Flashcards">
  <img src="docs/screenshots/quiz.png" width="24%" alt="Quiz">
  <img src="docs/screenshots/streak.png" width="24%" alt="Streak">
</p>
-->

## Features

- **AI tutor chat:** ask about words, grammar and everyday phrases. You can attach images, and search or export past chats. Long chats are compacted automatically: older turns become a short memory summary marked by a "Compacted Chat" divider, so the tutor keeps the context without overflowing the on-device model.
- **Flashcards:** spaced repetition (SM-2 style), so cards come back when you need them.
- **Kana trainer:** all 46 hiragana and 46 katakana in 10 rows, in the app's Material 3 Expressive style with animated stroke order, lessons, 4-option recognition and listening drills, and a writing session that rates each traced character through SM-2. Each lesson ends on a stats page with characters, strokes, time and row mastery. Rows unlock at 80% mastery, and both recognising and writing a character are scheduled with SM-2. No model or internet needed.
- **Quizzes:** practice and review your mistakes.
- **Dictionary:** offline Japanese-English dictionary (JMdict, downloaded once). Search with kanji, kana, romaji or English, listen to native Japanese pronunciation (TTS), and add words to a deck.
- **Learner profile:** save your goal, level, grammar focus and common mistakes. The tutor uses these notes to tailor its answers and can update them dynamically via tools.
- **Streaks:** calendar, statistics and a personal goal.
- **Themes:** Sakura, Olive and Sea, each in light and dark.
- **Interface languages:** English, German, Spanish, French, Italian, Portuguese, Russian, Japanese, Korean, Simplified and Traditional Chinese.

## Privacy

The AI runs on your device, and your chats, cards and progress are stored locally. An internet connection is needed to download models and the dictionary.

## Roadmap

- [x] Persistent storage for learning progress and learner profile
- [x] Let the AI tutor update your progress and learner profile automatically using dynamic tool calling
- [x] Offline Japanese Text-To-Speech (TTS) pronunciation in dictionary
- [x] Token-based context compression for long chats with a persistent memory summary
- [x] Offline kana trainer (hiragana & katakana) with stroke-order animations, tracing and SM-2
- [ ] More languages
- [ ] Learning Path customized to the Users Skill and Knowledge
- [ ] 2 Modes: Chat Mode (Already implemented) and Path Mode (Fully custom generated Learning Path)

## Tech stack

- [Flutter](https://flutter.dev) / Dart
- [LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM) for on-device inference, the same runtime family used by [Google AI Edge Gallery](https://github.com/google-ai-edge/gallery)
- Gemma 4 models from the [LiteRT community on Hugging Face](https://huggingface.co/litert-community)
- SQLite (`sqflite`) for local data
- Kotlin platform channels between Flutter and Android
- Designed using principles from https://m3.material.io

## Build from source

You need Flutter (Dart 3.12 or newer) with Android support.

```sh
git clone https://github.com/MisterB0/tutor-app.git
cd tutor-app
flutter pub get
flutter run --release
```

See [PROJECT_GUIDE.md](PROJECT_GUIDE.md) for what each file does.

## License and attribution

The code is licensed under the [Apache License 2.0](LICENSE).

The dictionary uses JMdict New Generation data, copyright the Electronic Dictionary Research and Development Group (EDRDG), under CC BY-SA 4.0. EDRDG does not endorse this app. See the [JMdict source](https://www.edrdg.org/wiki/JMdict_Next_Generation.html) and [EDRDG license](https://www.edrdg.org/edrdg/licence.html).

The kana stroke-order data in `assets/kana/strokes.json` is derived from [KanjiVG](https://kanjivg.tagaini.net/), copyright Ulrich Apel, under CC BY-SA 3.0.
