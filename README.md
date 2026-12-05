# Tutor Flutter app

Flutter implementation of the current Light Sakura Figma screens for Tutor.

## Run

Install Flutter with Android support, then generate the Android runner once and start the app:

```sh
flutter create --platforms=android --project-name tutur_app .
flutter pub get
flutter run -d android
```

To judge animation smoothness, use a profile build. Debug builds are JIT-compiled and
stutter noticeably on low-end phones:

```sh
flutter run --profile
# or install a release build
flutter build apk --release
```

## Performance

- `--dart-define=TUTUR_FRAME_LOG=true` prints every frame that misses the 60 Hz budget, with
  build and raster times, so a profile run can show where time goes.
- The database starts opening in `main()` before `runApp`, while the engine is still warming up.
  Startup then reads all of its settings in a single query, and the past-chat list is loaded a
  second later instead of blocking the first screen.
- Page changes keep the incoming page in a `RepaintBoundary`, freeze the outgoing page's tickers,
  and use a single full-screen opacity layer.
- The settings panel uses an opaque surface instead of a live `BackdropFilter`. A per-frame
  blur was the most expensive part of opening Settings, and translucency let menu labels
  ghost through the panel.
- `lib/util/safe_media_query.dart` replaces `NaN` insets that Android sometimes reports on the
  first warm-up frame. Without it, `SafeArea` produced `NaN` constraints and the shell crashed
  while building its `LayoutBuilder`.

## Structure

- `lib/theme/app_theme.dart` contains the three themes (Sakura, Olive, Sea), each with a light
  and dark variant, plus the `ThemeController` that persists the selection and appearance mode.
- `lib/screens/chat_screen.dart` and `lib/screens/menu_screen.dart` implement the main frames.
- `lib/screens/streak_screen.dart` is the streak page: calendar, best streak, monthly stats and a
  personal goal. It opens from the flame badge in the chat header.
- `lib/screens/settings_overlay.dart` implements the settings glass panel and its controls.
- `lib/l10n/` contains the lightweight localization layer. English strings double as keys, so a
  missing translation falls back to English instead of a blank label. The language picker follows
  the device locale by default and can be pinned to English, German, Spanish, French, Italian,
  Portuguese, Russian, Japanese, Korean, Simplified Chinese, or Traditional Chinese.
- `lib/widgets/chat_history_sheet.dart` is the searchable chat list. It filters titles and message
  text, opens a chat, deletes it after confirmation, and exports it through the Android share
  sheet (falling back to the clipboard on desktop).
- `lib/util/haptics.dart` centralises tap/select/success/warning feedback and honours the Haptics
  switch in Settings.
- `lib/data/network_status.dart` and `lib/data/share_text.dart` wrap the Android Wi-Fi and share
  channels; `lib/data/attachment_picker.dart` and the Android `MainActivity` implement image
  attachments: pictures are copied into app storage, rotated upright and sent to vision-capable
  models.
- `lib/study/spaced_repetition.dart` is the SM-2 style scheduler behind the review queue, and
  `lib/screens/flashcards_screen.dart` shows the due cards with Again / Hard / Good / Easy ratings.
- `lib/dictionary/japanese_query.dart` expands romaji, kana width and conjugations into dictionary
  forms; `lib/widgets/deck_picker_sheet.dart` is the "Add to deck" bottom sheet.
- `lib/widgets/model_picker.dart` implements the model selector and download list.
- `lib/widgets/page_morph.dart` slides, scales, and fades between pages with a single cached
  opacity layer, and `lib/widgets/bottom_morph.dart` morphs the composer into the menu's
  Settings pill. Every animated slot there has a stable key, so the pill keeps its own
  rectangle instead of inheriting the model picker's when the menu opens.
- `lib/app_shell.dart` owns screen state and composes those pieces.
- `assets/icons/` and `assets/images/` contain locally bundled assets exported from Figma.

The app stores chats, quizzes, and flashcard sets locally. Flashcard reviews are scheduled with
an SM-2 style algorithm: every card keeps a due date, interval, ease factor and lapse count, and
the menu shows how many cards are due. The Japanese-English dictionary is
downloaded on demand from JMdict and indexed on-device for offline search. It can be updated from
the Dictionary screen; an update is offered when the local copy is 30 days old. Each entry has an
"Add to deck" button that saves the word as a card in an existing or brand-new deck. Lookups accept
kanji, hiragana, katakana, romaji and English, and expand common conjugations back to the
dictionary form before searching.

Chats can be searched, deleted, and exported from the menu. "Reset User Data" in Settings asks for
confirmation and removes chats, messages, flashcards, quizzes, and streak history while keeping
downloaded models, the dictionary, and the user's theme, language, and other settings. When
"Download over Wi-Fi only" is on, model downloads are paused on mobile data and explain why.
The menu labels the study decks as Flashcards.

## Dictionary attribution

This app uses the Japanese-English JMdict New Generation data, copyright the Electronic Dictionary
Research and Development Group (EDRDG), under the Creative Commons Attribution-ShareAlike 4.0
license. EDRDG does not endorse this app. See the [JMdict source](https://www.edrdg.org/wiki/JMdict_Next_Generation.html)
and [EDRDG license](https://www.edrdg.org/edrdg/licence.html).

## Themes

Settings offers Sakura, Olive, and Sea, each with a light and dark variant, plus an appearance
mode (System, Light, Dark). Both the theme and the appearance are stored in the local database.
