# Tutur App – Umsetzungsplan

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
  (`TUTUR_FRAME_LOG=true` loggt Frames >16 ms; im Profile-Build mit Host-GPU auf dem Emulator p90 ≈22 ms gesamt / 17 ms Raster, kein Frame >33 ms)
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

## Offene Entscheidungen
- Der External-API-Schalter ist weiterhin nur eine Voreinstellung; die WLAN-Sperre ist jetzt aktiv.
