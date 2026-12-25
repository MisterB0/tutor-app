# Tutor App – Umsetzungsplan

Status: [x] erledigt und getestet, [~] umgesetzt, noch nicht auf dem Gerät getestet, [ ] offen.
Nach jedem Schritt: `flutter pub get`, `flutter analyze`, `flutter test`, App auf dem Handy starten.

## Phase 0 – Hygiene
- [x] `dev_dependencies` (flutter_test, flutter_lints) in pubspec.yaml
- [x] Kaputten Counter-Test ersetzt, Tests für Streaming-Controller

## Phase 1 – Startzeit
- [x] Startup-Trace (`[startup]`-Logs), Modell-Preload nach erstem Frame
- [x] Modell-Ladevorgänge serialisieren (Dart + Kotlin-Mutex)
- [x] Download-Event-Replay beim Start entfernt
- [x] Senden während das Modell lädt: App wartet statt Fehler
- [x] Launch-Hintergrund in Theme-Farbe
- [x] DB in `main()` vorwärmen, alle Start-Einstellungen in einer Query lesen, Chat-Liste erst nach dem ersten Frame laden (warm: erster Frame ≈ 180–240 ms, Storage ≈ 320 ms)

## Phase 2 – Streaming-Animation
- [x] StreamingTextController + StreamingMarkdownText (adaptiver Zeichen-Fade)
- [~] Scrollen während der Generierung: Follow-Modus stoppt sofort bei Berührung, "Nach unten"-Button
- [~] Perf: RepaintBoundary, Cache für fertige Zeilen, cacheExtent, weniger Rebuilds beim Tippen
- [~] Flüssigere Animationen: höchste Bildwiederholrate des Displays anfordern (Android), Streaming-Animation nach VSync-Zeitstempeln, Wellen-Anzeige ohne Widget-Rebuilds, Karten/Seiten als gecachte Layer

## Phase 3 – Kritische Bugs
- [x] Engine-Zustand/Mutex, Titel blockiert nicht, DST-Streak, Wörterbuch-Range-Suche
- [~] Streak: Flashcard-Sessions zählen jetzt (Quiz-Aktivität noch offen)

## Phase 4 – Robustheit
- [~] Stop-Button für die Generierung (Senden-Knopf wird zu Stop)
- [~] Kontextfenster: Token-Schätzung, automatischer frischer Chat + Transkript-Replay
- [~] Retry bei fehlgeschlagener Generierung (1x auf frischer Conversation)
- [~] Quiz/Flashcards: 1x Reparatur-Retry bei kaputtem JSON, freundliche Fehlermeldung statt Roh-JSON
- [~] Download: Speicherplatz-Check, SHA-256-Prüfung (wenn Hugging Face den Hash liefert)
- [~] Modelle in `noBackupFilesDir` (automatische Migration), Auto-Backup blockiert die DB nicht mehr
- [ ] Optionen von Quizfragen mischen
- [ ] Download auf Commit-Hash pinnen (braucht die exakte Revision der Modelle)
- [ ] WLAN-only-Option für Downloads
- [ ] Echte Tool-Call-Events statt Keyword-Heuristik
- [ ] JMdict-Import in Isolate, WAL-Modus
- [ ] `maxNumTokens` setzen (EngineConfig-API prüfen)

## Phase 5 – Features
- [~] Flashcards-Seite im Material-3-Expressive-Stil (Fortschritt pro Set, Session mit Federn-Animation, Undo, Zusammenfassung, Set zurücksetzen/löschen)
- [~] Quiz-Seite im selben Stil (Fortschritt, Ergebnisse speichern, Optionen mischen, Fehler-Review, DB v4 `quiz_attempts`)
- [~] Chat-Titel: zu lang -> ganze Wörter + "...", Menü einzeilig mit Ellipsis
- [~] Bildanhänge im Chat: Galerie-Picker (Kotlin-Channel), Vorschau mit Entfernen, EXIF-Korrektur, Vision-Inhalte an LiteRT-LM
  (Galerie, Vorschau, Senden und Persistenz im Emulator geprüft; Vision-Antwort mit einem echten Modell noch offen)
- [~] Streak-Seite: Kalender mit Monatsnavigation, beste Serie, Monats-/Gesamtstatistik, Ziel mit Wavy-Progress
  (alle drei Themes hell/dunkel und Ziel-Persistenz im Emulator geprüft)
- [x] Flüssige Seitenwechsel: gemeinsame `PageMorph`-Transition (Fade + Scale + Slide, richtungsabhängig, Reduced-Motion), Composer morpht in die Einstellungs-Pille, Streak-Seite als Lift-Overlay; Composer-Overflow beim Wachsen behoben (`ClipRect`/`OverflowBox`, gemeinsame `composerPillHeight`); die drei animierten Slots der unteren Leiste haben stabile Keys, damit die Pille beim Öffnen des Menüs nicht die Geometrie des Model-Pickers erbt (Öffnen ist jetzt exakt die Umkehrung des X-Schließens)
  (Widget-Tests für Composer-Höhen, Übergänge und die Pille-Geometrie in beide Richtungen; Composer mit Anhang im Emulator geprüft)
- [x] Performance-Pass für Übergänge: Seiten in `RepaintBoundary`, ausgehende Seite mit `TickerMode` eingefroren, opake Seiten sliden ohne Vollbild-Opacity, Dauer 320 ms; Settings-Panel opak statt per-Frame-`BackdropFilter` (kein Durchscheinen der Menü-Labels mehr); Einstellungs-Zahnrad dreht nur noch das Icon, nicht die Hexagon-Fläche; unsichtbarer unbestimmter Fortschrittsbalken wird nicht mehr gebaut; Composer-Pille ohne unnötigen `AnimatedContainer`/Clip
  (`TUTOR_FRAME_LOG=true` loggt Frames >16 ms; im Profile-Build mit Host-GPU auf dem Emulator p90 ≈22 ms gesamt / 17 ms Raster, kein Frame >33 ms)
- [x] Start-Crash behoben: Android meldet im ersten Warm-up-Frame `NaN`-Insets; `sanitizeMediaQuery` ersetzt sie durch endliche Werte, zusätzlich Guard im Shell-`LayoutBuilder`
  (Unit-Tests für `safe_media_query` und `shell_metrics`)
- [x] Spaced Repetition (SM-2): DB v6 (`due_at`, `interval_days`, `ease`, `reps`, `lapses`), Scheduler in `lib/study/spaced_repetition.dart`, Review-Queue mit Again/Hard/Good/Easy und Intervall-Vorschau, fällige Karten als Badge im Menü und pro Set, Review-Zusammenfassung; Practice-Modus speist den Scheduler ebenfalls, Undo stellt den exakten alten Plan wieder her
  (Scheduler-Unit-Tests inkl. Kappung und NaN-Schutz; kompletter Review-Durchlauf im Emulator geprüft)

## Phase 6 – Themes (Light Sakura / Olive Green / Sea Blue, je hell + dunkel nach Gerät)
Schrittweise, nach jedem Schritt testen:
- [x] T1 Fundament: Paletten für 3 Themes x hell/dunkel (ColorScheme + ThemeExtension für know/practice/tile), `themeMode` aus gespeicherter Einstellung (System/Hell/Dunkel), Auswahl in den Einstellungen speichern (`app_settings`), Theme-Kacheln schalten um und zeigen die aktuelle Helligkeit
- [x] T2 Gemeinsame Komponenten + Flashcards + Quiz auf Theme-Farben umstellen (`ExpressivePalette` entfällt, Flashcards nutzt `expressive_components.dart`)
- [x] T3 Chat, Menü, Onboarding auf Theme-Farben + Expressive-Stil
- [x] T4 Einstellungen, Modell-Picker, Dialoge
- [x] T5 Wörterbuch und Rest, Statusleiste/Navigationsleiste je nach Helligkeit, Tests für alle 6 Varianten
- [x] T6 `flutter analyze` sauber (0 Issues): Curly-Braces, `scrollCacheExtent`, Null-aware-Elemente; die 16 `deprecated_member_use`-Hinweise auf `package:flutter/material.dart` sind pro Import gezielt unterdrückt
- [ ] Migration auf `package:material_ui` verschieben, bis `flutter_markdown_plus` es ebenfalls nutzt (sonst zwei `Theme`-Klassen im Markdown-Pfad)
- [x] Spaced Repetition (SM-2) für Flashcards; FSRS später optional
- [x] Wörterbuch: „In Deck übernehmen“ – Plus-Button pro Eintrag, Deck-Auswahl oder neues Deck im Bottom-Sheet, Duplikat-Schutz, „Open deck“-SnackBar springt direkt ins Deck
- [x] Wörterbuch: Romaji→Kana, Hiragana/Katakana-Normalisierung, ず/づ + じ/ぢ, Deinflection (höflich, て/た, ない, Passiv, Kausativ, Konditional, Potential, Adjektive) in `lib/dictionary/japanese_query.dart`; Suche expandiert pro Begriff in Kandidaten und rankt exakte Treffer zuerst
- [ ] Wörterbuch: Prioritäts-Tags (common/news/ichi1 usw.) und bessere Treffer-Sortierung
- [~] Japanische Schrift bündeln (Noto Sans JP); UI-Locale ja ist vorhanden
- [ ] TTS (ja-JP), Furigana, Handschrift
- [x] Chats durchsuchen (Titel + Nachrichten), löschen und über den Android-Share-Sheet exportieren
- [x] "Reset User Data" angeschlossen: 3 Sekunden halten, bestätigen, Chats/Karten/Quizze/Streak löschen; Modelle, Wörterbuch und Einstellungen bleiben
- [x] WLAN-Schalter funktioniert: Modell-Downloads sind auf mobilen Daten gesperrt und erklären den Grund
- [x] Haptisches Feedback (`lib/util/haptics.dart`) für Taps, Auswahl, Tool-Abschluss und Fehler, mit Schalter in den Einstellungen
- [x] Lokalisierung: `lib/l10n/` mit 11 Sprachen (Englisch als Fallback), Geräte-Locale als Standard, Sprachauswahl in den Einstellungen; neue Funktionen sind übersetzt, die übrigen Seiten folgen schrittweise
- [x] Flashcards statt Flipcards im Menü und in der internen Tool-Benennung
- [x] Modell-Hinweis: Wenn kein Modell installiert ist und die Hauptseite erscheint, öffnet sich einmal pro Sitzung ein Material-3-Expressive-Popup (`lib/widgets/model_setup_dialog.dart`) mit dem empfohlenen Modell und direktem Einstieg in die Modellauswahl

## Phase 7 – Kana-Trainer (Hiragana & Katakana, offline)
- [x] Datenmodell `lib/kana/kana_data.dart`: 46 Hiragana + 46 Katakana in 10 Reihen (a…wa) mit Hepburn-Romaji, `findByChar`/`forScript`/`forRow`
- [x] DB v8: Tabelle `kana_progress(char, mode, due_at, interval_days, ease, reps, lapses, reviewed_at, PRIMARY KEY(char, mode))`, `getKanaProgress()`, `saveKanaReview()`, `getDueKanaCount(mode, chars)` (skriptbezogen), Einbindung in `resetUserData()`
- [x] Sitzungslogik `lib/kana/kana_session.dart`: 4-Antworten-Übungen (Zeichen→Romaji, Romaji→Zeichen, Ton→Zeichen), Freischaltung ab 80% gemeisterter Zeichen, gesperrte Reihe stoppt die Kette, Fehler werden am Sitzungsende erneut gestellt
- [x] `lib/screens/kana_screen.dart` im Material-3-Expressive-Stil: Mastery-Hero mit Fortschrittsring und Fälligkeits-Chips, animierte Reihen-Karten (Sperr-Shake), Lektionsseiten mit Strichfolge, Erkennungs-Quiz, Schreibsitzung, Ergebnisansicht; Seitenwechsel via `PageMorph`, wellige Fortschrittsbalken, gestaffelte Auftritte, reduzierte Bewegung wird respektiert
- [x] Menüeintrag „Kana Trainer" (あ) und Navigation in `app_shell.dart`
- [x] `assets/kana/strokes.json`: KanjiVG-Strichpfade aller 92 Zeichen (109×109, CC BY-SA 3.0), geladen über `lib/kana/kana_strokes.dart` (`path_parsing`)
- [x] `lib/widgets/stroke_canvas.dart`: animierte Strichfolge (`PathMetric`, Nummern, Replay, Reduced-Motion), Schreibfläche mit blasser Vorlage, Hinweis nach 2 Fehlern, Reset/Skip
- [x] `lib/kana/stroke_matcher.dart`: 32-Punkt-Resampling, Normalisierung 0..1, Start/Ende ≤ 0.18, mittlerer Abstand ≤ 0.12; robust gegen doppelte Punkte
- [x] SM-2 im Modus `write`: 0 Fehler = Good, 1 = Hard, ≥2 = Again
- [x] Übersetzungen der neuen Kana-Texte in allen 10 Zielsprachen (Englisch ist der Schlüssel)
- [x] Abschlussseite nach jeder Lektion mit Statistiken (Zeichen, Striche, Zeit, Reihen-Fortschritt) und direktem Einstieg in Üben/Schreiben
- [x] Tests: `test/kana_test.dart` (Daten, Freischaltung, Quiz, Bewertung, Strichdaten, Widgets, `KanaScreen` in allen Themes) und `test/stroke_matcher_test.dart`; `flutter analyze` 0 Issues, 186 Tests grün
- [x] Manuelle Prüfung auf dem Gerät bestanden: alle 3 Themes hell/dunkel, Schreiben mit dem Finger, Reihen-Freischaltung
- [ ] V2: Dakuten/Handakuten, Kombinationen (きゃ), Furigana, Handschrift-Erkennung

## Offene Entscheidungen
- Der External-API-Schalter ist weiterhin nur eine Voreinstellung; die WLAN-Sperre ist jetzt aktiv.

## Phase 8 – Story Mode Politur und Verbindung (feature/story-mode-polish)
- [x] Phase 0 – Bestandsaufnahme: `docs/polish-audit.md` mit Screen-Matrix, Metriken und `Colors.*`-Fundstellen.
- [x] Phase 1 – Gemeinsames Fundament: `ExpressiveColors` semantische Aliase (`success`, `error`, `star`), `ExpressiveMetrics` (`lib/theme/expressive_metrics.dart`: `pageHorizontal`, `pagePadding`, `sheetPadding`), `PracticeFrame`, `FeedbackBar`, `ResultView`, Kontrast-Tests (>= 4.5:1) und Widget-Tests für alle 6 Themes und Text-Skalierung 1.0 & 2.0 (`test/phase1_foundation_test.dart`).
- [x] Phase 2 – Lektion und Einstufung neu verdrahten: `lesson_screen.dart` und `placement_screen.dart` auf `PracticeFrame`, `FeedbackBar`, `ResultView` umgestellt; rohe Farben entfernt; fehlerhafte Aufgaben werden am Ende der Lektion wiederholt (deduped by exercise id); Sterne-Berechnung nach Erstversuch; Flashcard-Set-Titel lokalisiert; `_progress` rechnet Repeat-Queue ein; Match-State pro Exercise gehoben; `_answered` Mutation in Build entfernt; `_toggleRomaji` Race/Mounted-Guard + Serialisierung; `_handleCloseRequested` Double-Dialog-Guard; `_completeLesson` Fehler/Mounted-Guard; ungenutzte `correctSubtitle` entfernt; Option-Tiles `onTap: null` wenn beantwortet; Fertig/Weiter-Label kontextabhängig.
- [x] Phase 3 – Romaji korrekt: Hepburn-Konverter in `lib/kana/romaji.dart`, Unterstützung für Digraphen, っ/ッ, ー, ん (n'), globale `showRomaji`-Einstellung in `PathPreferences`; Unit-Tests (`test/romaji_test.dart`) inkl. Validierung aller Wörter & Sätze aus `curriculum.json`. Standalone `ヴ` → `vu` gefixt; Sokuon-Konsonanten-Klasse um `j` erweitert (`じゃ/ジャ` → `jja/jja`).
- [x] Phase 4 – Verbindungen: Wortfehler-Statistik `recordPathWordResult` bei jeder Antwort aufgerufen (`test/path_word_stats_test.dart`); Top-Bar responsive für 320 dp und 2.0x Schriftgröße mit 48x48 min Touch-Targets (`test/top_bar_test.dart`); Android-Back-Dialog bei in-flight Lektions-Fortschritt; leere & Fehlerzustände abgesichert. Placement: `_correctAnswers` Rollback bei Back-Navigation; `_progress` Math für Beginner vs Advanced; Option-Tiles disabled nach Antwort; Level/Interests Spacing-Polish.
- [x] Phase 5 – Path Screen Polish: Unit-Vocab Row overflow-sicher (Expanded/Flexible), Reading ausgeblendet wenn gleich Writing; Metric-basierte Paddings/Radius (`ExpressiveMetrics.pageHorizontal`/`borderRadius`); Semantics auf tappbaren Headern/Chips; Double-Tap Modal-Guards; `_UnitHeader` zu Stateful mit `_sheetOpen` Guard; Intro/Header/Sheet Typografie & Spacing bereinigt.
- [x] Phase 6 – Shared Widgets Polish: `FeedbackBar` lokalisiert (Correct!/Not quite/Continue), Text-Scale overflow-safe; `ResultView` `star` Color, flexible Metric-Breiten, `Result` lokalisiert; `PracticeFrame` Header overflow-safe, `RepaintBoundary`, metrics-based padding.
- [x] Phase 7 – Expressive Components: `ExpressiveTile` Semantics/disabled/selected, pressed radius lerpt zu `circular(16)` respecting `widget.radius`, reduce-motion; `StaggeredEntrance` `enabled` Flag + reduce-motion; `ExpressiveStatTile` FittedBox placeholder, maxLines 2 label, count-up skip bei reduce-motion; `ExpressiveMiniChip`/`ConnectedGroupButton` reduce-motion.
- [x] Phase 8 – Store & AppShell Hardening: `LocalLearningStore` `getPathLesson` parst Single-Row; `completePathLesson`/`savePathLessonProgress`/`recordPathWordResult` Transaktionen/atomare Upserts; `close()` cleared Singleton; `resetUserData`/`resetPathMode` clearen Path-Settings. `app_shell.dart` mounted-Guards nach Awaits; `_refreshPath` Concurrency-Guard; `_pathCurriculum` null-safe; `_streamResponse` dispose cleans up; `_sendPromptInner` Setup in try; `_setHomeMode` re-checkt Mode nach Awaits.
- [x] Phase 9 – Translations: 24 Story Mode/Placement Keys zu DE hinzugefügt (Leave placement?, placement progress, level/interest prompts, exercise labels, Result, etc.); in Phase 11 wurden alle 216 leeren Einträge in allen Nicht-Englisch-Sprachen gefüllt; `localization_test.dart` prüft Key-Parity, Nicht-Leer-Werte und erhaltene `{placeholders}`.
- [x] Phase 10 – Doku: `README.md`, `PROJECT_GUIDE.md`, `PLAN.md` aktualisiert (Test-Count 281, neue Theme-Farbe `star`, Metrics/Components/Keys dokumentiert).
- [x] Phase 11 – UI-Feinschliff: Top-Bar auf 44 dp Höhe vereinheitlicht, Streak-Pille zentriert und mit Semantics versehen; Chat/Path-Switcher rundere Ecken; Romaji-Toggle als Icon-Pille rechts mit Primary-Highlight; Quiz-Prompt oben fixiert; TTS auf Japanisch-Antworten in Lektion, Einstufung und Quiz (`JapaneseTts.containsJapanese`-Guard); Morph-Übergänge für Story Mode (Lektionsabschluss via `PageMorph`, `PracticeFrame`-Schritte mit Slide+Scale+Fade und Top-Anchoring gegen Layout-Sprünge); Path-Top-Scrim gegen durchscheinenden Scroll-Inhalt; Einstellungen lang-locale-fest (API-Zeile, Theme-Kacheln via `FittedBox`, 48-dp-Ziele); alle 216 leeren Übersetzungen gefüllt.
- [x] Phase 12 – On-Device-Prüfung & Tests: Android-Emulator `Pixel_10_Pro_XL` (Deutsch/Englisch, Einstellungen, Story-Mode-Lektion, Romaji-Toggle); neue Tests für TTS-Guard, Übersetzungsvollständigkeit, `PracticeFrame`-Layoutstabilität und deutsche Einstellungen; 287 Tests grün, `flutter analyze` sauber.
- [x] Phase 13 – Doku: `README.md`, `PROJECT_GUIDE.md`, `PLAN.md` und `docs/polish-audit.md` für den UI-Feinschliff aktualisiert.

## Story-Modus: Generierung im Hintergrund (24.12.2026)
- [x] Prüfung der KI-Sätze (`LessonValidator`), Einbau in die Lektion, „Fehler melden“ mit Rückfall auf den festen Text
- [~] Generator, Warteschlange (`path_jobs`, 2 Lektionen voraus, 3 Versuche) und Koordinator mit Vorrang für den Chat. Logik mit Fake-Modell getestet, noch nicht mit echtem Modell
- [~] Abbruch stoppt jetzt auch nativ die Generierung (`cancelProcess`), betrifft auch den Stop-Knopf im Chat
- [x] Politur: gemeinsamer Aktionsknopf, gleiche Ränder, Knoten wechseln animiert ihren Zustand, Quiz nutzt `PageMorph`
- [ ] Auf echtem Gerät prüfen: Job mit E2B und E4B, Chat senden während eines Jobs, Dauer, Akku und Wärme, Qualität der Sätze
- [ ] Japanisch-Inhalte in `curriculum.json` von einer Person mit Japanischkenntnissen prüfen lassen

## Version 1.4.3 (24.12.2026)
- [x] Eine gemeinsame Topleiste über Chat, Pfad und Streak; der Schalter gleitet statt umzuspringen
- [x] Streak-Bubble mit gleichmäßigem Rand in der Leiste, die Streak-Seite wächst aus ihr heraus (`BubbleReveal`)
- [x] Ring um Lektionen mit fälliger Wiederholung in der Themefarbe
- [x] `PageMorph` baut die verlassene Seite nicht mehr neu auf (Scrollposition bleibt, weniger Ruckler)
- [ ] Auf dem Handy ansehen

## Version 1.4.4 (24.12.2026)
- [x] Einstellungen: Kopf-Bubble deckungsgleich mit dem Menü, einheitliche Abstände, alles in einem Scrollbereich
- [x] Menü: Fällig-Anzeige bündig rechts, X mittig in der Bubble
- [~] Pfad-Einstieg als Chat mit dem Tutor; Fragen mit Gemma E4B (Ollama) auf dem PC erprobt, noch nicht auf dem Handy
- [~] Zweiter KI-Durchgang prüft Lektionssätze: am PC bestanden 17 von 24 Lektionen im ersten Versuch, einzelne holprige Sätze bleiben

## Version 1.4.5 (24.12.2026)
- [x] Zeichen an jeder Lektion und Text beim Antippen: persönliche Sätze geplant, werden geschrieben, bereit
- [x] Release-Build behält die LiteRT-LM-Klassen (`android/app/proguard-rules.pro`); Laden auf dem Handy noch zu bestätigen

## Version 1.5.0 (24.12.2026)
- [x] Externe KI-API: sieben Anbieter und eigene Adresse, Modelle in der Auswahl, Schlüssel verschlüsselt im Android Keystore
- [~] Mit echter API nur über Ollama geprüft; bei den sieben Anbietern nur Adresse und Ablehnung eines falschen Schlüssels
- [x] Favoriten durch langes Halten, mit Stern ganz oben
- [x] Einstiegs-Chat, Lektions-Vorbereitung und Chat während eines Jobs im Emulator mit Gemma E4B über Ollama geprüft
- [x] Fehler behoben: Nach „Lernpfad zurücksetzen“ blieb das Menü über dem neuen Einstieg liegen

## Version 1.5.1 (24.12.2026)
- [x] Gemma lädt wieder: LiteRT-LM 0.21.0 statt 0.18.1. Die Modelldatei vom 14.12.2026 speichert Gewichte in eigenen Abschnitten und braucht mindestens 0.19. Auf dem A024 bestätigt
- [x] Modell-Downloads auf eine feste Version gesetzt, damit ein neues Format die App nicht wieder überrascht
- [x] Kurze Fehlermeldungen mit „Details“
- [x] Ausgewähltes Modell mit Rahmen, Modellauswahl und Chat-Eingabe im Pfad ausgeblendet

## Phase Tempo – schnellere KI, auch auf schwächeren Handys (geplant am 24.12.2026)

Stand im Code (`MainActivity.kt`, litertlm-android 0.21.0): GPU mit CPU-Rückfall, `cacheDir` gesetzt,
eine Unterhaltung wird über die Nachrichten wiederverwendet. Nicht genutzt: Speculative Decoding (MTP),
`BenchmarkInfo`, `maxNumTokens`. Vision läuft beim Laden immer mit, auch ohne Bild.
Testgerät A024: Snapdragon SM8735, 12 GB RAM. Ob die GPU dort wirklich genutzt wird, ist nicht gemessen.

### Stand 25.12.2026 (1.8.0)
Gemessen mit E4B auf dem A024 (Model Test): GPU+MTP ~25 statt ~17 Tokens/s, erstes Wort 0,7 s (CPU 4 s).
Umgesetzt: MTP (GPU immer, CPU nur E4B) mit Rückfall ohne MTP, Backend in Log und Testbericht, kein
Modell-Titel auf der CPU, `maxNumTokens` 4096 unter 7 GB RAM.
Offen: Vision erst bei Bedarf laden (der Test misst jetzt "no vision"), System-Prompt kürzen bzw. Session
mit `clone()` (Nutzen klein auf GPU), Modell bei Speicherwarnung entladen, Werte für E2B.
Japanische Antworten mit MTP traten im Test ohne die Sprach-Erinnerung des Chats auf; erneut messen.

### Messen (zuerst, vor jeder Änderung)
- [ ] `ExperimentalFlags.enableBenchmark = true`; nach jeder Antwort mit Tag `Tutor` loggen:
      Backend, Ladezeit, Zeit bis zum ersten Token, Prefill- und Decode-Tokens/s (`BenchmarkInfo`).
- [ ] Drei feste Prompts (kurze Frage, Erklärung mit ~300 Wörtern, Karteikarten als JSON), je 3 Läufe,
      E2B und E4B, GPU und einmal erzwungen CPU. Handy kühl, nicht am Ladekabel, Median notieren.
- [ ] RAM während der Antwort: `adb shell dumpsys meminfo com.misterb0.tutor`.
- [ ] Ablesen: `adb logcat -s Tutor`. Danach immer nur EINE Änderung und erneut messen.

### Änderungen, nach erwartetem Nutzen
- [ ] 1. MTP an: `EngineConfig(speculativeDecodingConfig = ...)` (in 0.21.0 vorhanden; die Google-Doku
      zeigt noch das ältere `ExperimentalFlags.enableSpeculativeDecoding`). Google nennt bis 2,2x Decode
      auf Handy-GPU, bis 1,5x auf CPU. Auf der CPU bei E2B laut Google teils etwas langsamer: dort nur
      nach Messung. Prüfen: JSON für Karten/Quiz/Lektionen bleibt gültig, Tool-Aufrufe funktionieren,
      Modelldatei enthält den Drafter (sonst ggf. neu laden: vorher Bennet fragen).
- [ ] 2. Backend sichtbar machen und GPU-Rückfall prüfen. Google (S26 Ultra): Prefill GPU ~7x CPU.
- [ ] 3. Weniger Prefill: Wie oft wird die Unterhaltung zurückgesetzt (Kompaktierung, Lektionen im
      Hintergrund, Titel)? System-Prompt kürzen, Tools nur bei Bedarf, Titel auf schwachen Geräten
      aus den ersten Wörtern bilden. Danach ggf. Session-API mit `clone()` für einen vorberechneten Anfang.
- [ ] 4. Vision erst laden, wenn ein Bild angehängt ist (Effekt unbekannt: messen).
- [ ] 5. Schwache Geräte: E2B empfehlen, `maxNumTokens` begrenzen, Modell bei Speicherwarnung entladen.

Nicht übernehmbar aus Colibri: das Nachladen einzelner MoE-Experten von der Platte. Das setzt ein
Mixture-of-Experts-Modell und eine eigene Engine voraus; Gemma E2B/E4B mit LiteRT-LM ist beides nicht.

Quellen: https://developers.google.com/edge/litert-lm/models/gemma-4 ,
https://developers.google.com/edge/litert-lm/android , https://github.com/JustVugg/colibri
Bekannter Haken: MTP war laut Issue auf Tensor G6 langsamer (LiteRT-LM #2227).
