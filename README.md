# Tutor

![Tutor: learn Japanese, Korean, Spanish and English](docs/images/hero.png)

A language learning app for Android with an AI tutor that runs on your phone. Learn Japanese, Korean, Spanish or English.

No account and no cloud needed. Once the model is downloaded, you can learn offline. An external AI is optional.

**Your look:** seven themes in this picture, plus your own colours.

![One chat page in seven themes: Sakura, OLED, Sea, Olive, Rose, Mocha and Sunset](docs/images/themes.png)

**Four languages:** ask the same question in each of them.

![How to order a coffee in Japanese, Korean, Spanish and English](docs/images/languages.png)

**More than a chat:** a learning path, lessons, writing, flashcards, quizzes and streaks.

![Learning path, lesson, streak and XP, kanji writing, flashcards and a quiz](docs/images/features.png)

<sub>Edited screenshots of the app with sample chats and progress.</sub>

## Installation

1. Open the [latest release](https://github.com/MisterB0/tutor-app/releases/latest) on your Android phone and download the `.apk` file.
2. Open the file. If Android asks, allow your browser or file manager to install unknown apps.
3. Start Tutor. The setup checks your device and suggests a model.
4. Download the model (Wi-Fi recommended) and start chatting. If you skip this, Tutor reminds you on the main page that installing a model unlocks chat, quizzes and flashcards, and takes you straight to the model picker.

| Model | Download size | Best for |
| --- | --- | --- |
| Gemma 4 E2B | about 2.5 GB | more devices |
| Gemma 4 E4B | about 3.6 GB | best answers, needs a stronger phone |

## What's new in 2.4

- **Build Korean words from letters:** a new playground under **Menu > Hangul > Build words**. Type on a Korean keyboard and watch the letters join into syllables. Below the word you see how it is read and what it means, and you can listen to it, say it back or add it to a flashcard deck. A single letter already shows its sound.
- **Building words in quizzes:** drag the letters to their place in the syllable, or tap them. The quiz page has its own rounds, starting with words from your path. In Korean quizzes made by the tutor, some questions are built instead of chosen.
- **Question, filler and linking words** on the path in all four courses, such as "why", "well" and "because".
- **A better start chat:** it asks how well you read and checks a few words itself, with buttons to answer. It asks one thing at a time and also answers your questions.
- **The tutor stays in your language:** every app language now gets its explanations in that language.
- **Phones held sideways** keep room for what you type, and pages run on under the system bars.
- Many fixes for progress, undo, backups, stopping answers, large text and the back button.

## What's new in 2.3

- **Speaking exercises understand you better:** they now catch short words such as 저, compare by sound and count small slips as "almost right", with the part that was off marked in the word.
- **Tap again when you are done** and your answer is checked right away. Colours circle around the microphone while it records, and it closes as soon as you leave.
- **XP after every lesson:** the points count up, your daily goal fills and the card lights up. It also shows how many exercises the AI wrote for you.

## What's new in 2.2

- **A path that fits your goal:** at the end of the start chat the AI puts the topics in order for you. Going on a trip? Hotel, airport and finding the way come first. Without a model, fixed rules do the sorting.
- **The start chat works for every language** and counts what you say about your level, so you can skip the greetings if you already know them.
- **Three new topics** in every course: airport, hotel and emergency.
- **Speaking exercises** on the path, using your phone's own offline speech recognition.
- **Can't listen or speak right now?** One tap pauses those exercises for 30 minutes.
- A note appears when the tutor takes longer than usual.
- The exported log shows how your path was sorted. It includes what you wrote in the start chat.

## What's new in 2.1

- **Home screen widgets:** today's streak and daily goal, the character of the day, shortcuts and your next lesson.
- Each widget has its **own settings**: theme, light or dark, your own colours and transparency, independent of the app.
- **Energy saver:** the model is loaded only when you send a message and freed soon after.
- The model now stays loaded for two minutes after use, so follow-up answers start faster. One that was loaded but never used is freed after twenty seconds.
- The English course explains in every app language.

## What's new in 2.0

**Four languages, each with its own path**
- Learn **Japanese, Korean, Spanish or English**. Every language has its own chats, cards, progress, learning path, dictionary and tutor instructions.
- Korean, Spanish and English start with 12 units each. These courses are a **first version and have not been checked by native speakers**. The English course explains in your app language (in German if the app is in English).
- **Hangul trainer** with all 40 letters, and a reading toggle for Romaji or Korean romanization that works during a lesson.
- **Say it back** in every language. The speech packs are requested during setup.

**Motivation**
- **XP, levels and badges**, with a daily goal. A switch turns them off.
- A new **statistics page**: the last seven days against your goal, set with a slider that snaps into place.
- **Smarter reminders** that fit the time of day.

**Design**
- A new onboarding with theme choice, ending in a small animation once the model has arrived.
- Material 3 Expressive throughout: button groups that react to your finger, "find the pairs" tiles that merge, light and motion on the path, tablet and landscape layouts.
- Quizzes and flashcard sets appear in the chat as a preview you can tap.

**Performance**
- The model is loaded when you start typing and released when nothing needs it, so the app stays light while you read, practise or browse.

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

## Features

- **Story Mode (Guided Learning Path):** a 2-mode app (Chat | Path) with an S-curve path of short units, one path per language (in Japanese: Greetings, Self-Introduction, Numbers, Food/Ordering, Everyday Verbs, Places, Family, Time, Weather, Clothes, Hobbies, Health, Airport, Hotel, Emergency, with Hiragana and Katakana in small steps between them) and two new words per lesson. Has a fixed curriculum and works 100% offline, also without a model. With a Gemma model installed, the next two lessons are prepared in the background with new sentences for your interests and weak words. Every sentence is checked first, and mistakes can be reported. Powered by a unified `PracticeFrame`, `FeedbackBar`, `ResultView`, central `ExpressiveMetrics`, Hepburn Romaji engine (`Romaji`), an icon-only Romaji pill that highlights when active, morph transitions between path, exercises and results, Japanese TTS when picking Japanese answers, word accuracy error stats, failed exercise retry, responsive 320 dp top bar with 48x48 min touch targets, and automatic SM-2 flashcard deck generation per unit.
- **AI tutor chat:** ask about words, grammar and everyday phrases. You can attach images, and search or export past chats. Long chats are compacted automatically: older turns become a short memory summary marked by a "Compacted Chat" divider, so the tutor keeps the context without overflowing the on-device model.
- **Placement & Onboarding:** with a model installed, the tutor gets to know you in a short chat and reacts to every answer. Without one, a quick test finds your starting point. Your goal decides the order of the topics.
- **External AI (optional):** connect OpenAI, Anthropic, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek or any OpenAI-compatible address with your own key. Their models appear next to the local ones; hold a model to pin it as a favorite.
- **Flashcards:** spaced repetition (SM-2 style), so cards come back when you need them.
- **Hangul trainer and playground:** all 40 Korean letters with stroke order, plus a Korean keyboard to build words and see how they are read and what they mean. Words of the course are explained in German or English, all others in English from the dictionary.
- **Kana trainer:** hiragana and katakana including the voiced and combined characters, in the app's Material 3 Expressive style with animated stroke order, lessons that end with writing, 4-option recognition and listening drills, and a writing session that rates each traced character through SM-2.
- **Quizzes:** practice and review your mistakes with Material 3 Expressive animations, a prompt pinned to the top, Japanese pronunciation when picking Japanese answers, and a "New best score" badge. In Korean, some answers are put together from their letters.
- **Dictionary:** offline, downloaded once per language. Japanese uses JMdict (search with kanji, kana, romaji or English). Spanish and English are explained in German, Korean in English, from [Wiktionary](https://www.wiktionary.org) (CC BY-SA 4.0). Listen to words with the phone's voice and add them to a deck.
- **Learner profile:** save your goal, level, grammar focus and common mistakes. The tutor uses these notes to tailor its answers.
- **Kanji:** the trainer also teaches about 100 kanji of the first level, with stroke order and writing practice. Lessons and flashcards can show words in kanji with the reading above (漢字 switch). Stroke data from [KanjiVG](https://kanjivg.tagaini.net) (CC BY-SA 3.0).
- **Say it back:** the microphone next to a new word or dialogue line records once, turns it into text with the phone's own offline recognition, and shows whether it was right, almost right or something else. Lessons on the path end with speaking too.
- **Four languages to learn:** Japanese, Korean, Spanish or English, chosen at the start or under Menu → More. Each keeps its own chats, cards, progress, path and dictionary. Kana and kanji belong to Japanese, Hangul to Korean.
- **Your own cards:** make sets and add, change or delete single cards. Every speaker button has a slow one next to it.
- **Streaks and XP:** calendar, levels, badges, a daily goal and reminders that fit the time of day.
- **Backup:** Settings saves your progress, cards, quizzes and chats to a file you place yourself, also in a cloud drive, and restores it. API keys and models are not in it.
- **Home screen widgets:** Today, character of the day, shortcuts and next lesson. Long-press your home screen, choose Widgets, then Tutor.
- **Themes:** Sakura, Olive, Sea, Rose, Sunset and Mocha in light and dark, plus OLED black and your own colours.
- **Interface languages:** English, German, Spanish, French, Italian, Portuguese, Russian, Japanese, Korean, Simplified and Traditional Chinese, with every UI string translated.

## Privacy

By default the AI runs on your device, and your chats, cards and progress are stored locally. If you turn on an external AI and use one of its models, your chats, images and lesson requests go to that provider. Your API key is stored encrypted on the phone. The log you can export in Settings contains your start chat and stays on the phone unless you share it. An internet connection is needed to download models, dictionaries and speech packs. At start, the app also asks GitHub whether there is a newer release.

## Roadmap

- [x] Persistent storage for learning progress and learner profile
- [x] Let the AI tutor update your progress and learner profile automatically using dynamic tool calling
- [x] Offline Japanese Text-To-Speech (TTS) pronunciation in dictionary
- [x] Token-based context compression for long chats with a persistent memory summary
- [x] Offline kana trainer (hiragana & katakana) with stroke-order animations, tracing and SM-2
- [x] Learning Path customized to the User's Skill and Knowledge (Story Mode)
- [x] Dual Mode Switcher (Chat Mode | Path Mode) with full offline support and optional AI personalization
- [x] Korean, Spanish and English with their own learning paths (2.0.0)
- [ ] Courses for Korean, Spanish and English checked by native speakers
- [x] A better keyboard layout in landscape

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
