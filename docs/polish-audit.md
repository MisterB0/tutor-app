# Tutor UI & Architecture Audit: Polish und Verbindung

**Datum:** 18.12.2026  
**Branch:** `feature/story-mode-polish`  
**Ziel:** Bestandsaufnahme der UI-Komponenten, Farbsysteme, Metriken und Fehlerstellen vor der Überarbeitung von Pfad, Lektion und Einstufung.

---

## 1. Übersicht der Screens (Screen-Matrix)

| Screen | AppBar / Kopfzeile | Fortschrittsanzeige | Feedback-Art | Abschlussseite | Übergänge | Rohe Farben (`Colors.*`) | Rohe TextStyles (`fontSize: ...`) | Feste Radien |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Kana** (`kana_screen.dart`) | Custom Header (Modus, Reihen, Filter, Settings) | `WavyProgressIndicator`, `ProgressRing` | Echtzeit-Strichgenauigkeit & Animation, `knowContainer`/`practiceContainer`, Haptik | `_SessionResultView` (Strich-Details, Genauigkeit, Zeit, Reihen-Fortschritt, `StaggeredEntrance`) | `PageMorph`, `AnimatedSwitcher`, `StaggeredEntrance`, `MediaQuery.disableAnimations` | `Colors.transparent` | 164, 92, 48, 34, 32, 30, 24, 23, 20, 19, 18, 17, 16, 15, 14, 13 | 38, 36, 34, 26, 24, 20, 18 |
| **Pfad** (`path_screen.dart`) | Integrations-Kopfzeile via `AppTopBar`, Sheet mit custom Titel | Sterne pro Knoten (1-3), Fortschritts-Anzeige im BottomSheet | BottomSheet bei Knoten-Tap, Start-/Praxis-Aktionen | Keine direkte Abschlussseite (leitet zu Lektion/Kana weiter) | BottomSheet Entranced, `AnimatedBuilder` für Pulse/Scroll | `Colors.transparent` | 30, 22, 20, 17, 15, 14, 13, 12, 11.5, 11, 10.5, 10 | 28, 22, 14, 10, 2 |
| **Lektion** (`lesson_screen.dart`) | Standard Material `AppBar` mit Schließen-Button | `LinearProgressIndicator` (Standard Material) | Kachel-Hintergrund wechselt direkt auf `Colors.green.shade100` / `red.shade100`. Keine FeedbackBar | Gelber Trophy-Icon (`Icons.emoji_events`, `Colors.amber`), harte Sterne (`Colors.amber`), harter Text `"Pfad: ..."` | Harte `setState`-Wechsel ohne Slide/Fade | `Colors.green.shade100`, `Colors.red.shade100`, `Colors.amber` 🚨 | 32, 28, 24, 20, 18, 16, 15, 14, 13, 12 | 18, 16, 12, 4 |
| **Einstufung** (`placement_screen.dart`) | Minimal-Leiste mit `LinearProgressIndicator` | `LinearProgressIndicator` (Standard Material) | Kachel-Farbe `Colors.green.shade100`/`red.shade100`, Icons `Colors.green`/`red` | Empfehlungskarte mit Prozentwert und Neustart-Button | Harte `setState`-Wechsel | `Colors.green.shade100`, `Colors.red.shade100`, `Colors.green`, `Colors.red` 🚨 | 26, 20, 18, 17, 15, 13 | 24, 22, 18, 16, 8 |
| **Quiz** (`quiz_screen.dart`) | Custom Bar (Titel, Punktestand, Fortschritt) | Custom linearer Balken | Optionsauswahl mit `knowContainer`/`practiceContainer` | Quiz-Abschlusskarte (Punkte, Genauigkeit, SRS-Breakdown) | `AnimatedSwitcher`, Card Animations | `Colors.transparent`, `Colors.black` | 28, 20, 18, 16, 14, 12 | 36, 32, 28, 20, 18 |
| **Flashcards** (`flashcards_screen.dart`) | Custom Bar (Kategorien, SRS-Filter, Modus) | Zähler (z. B. 1/15) + SRS-Badge | Karten-Flip, Rating-Buttons (Again, Hard, Good, Easy) | Deck-Abschlusskarte mit Bewertungsstatistik | `PageController` Swipes, 3D Flip | `Colors.black` | 50, 46, 20, 19, 18, 16, 15, 14, 13, 12, 11 | 40, 32, 20, 18, 14 |
| **Chat** (`chat_screen.dart`) | Integration via `AppTopBar` / Header | Streaming-Text-Indikator, Typing Dots | Bubble-Highlights, Modell-Banners | N/A (Kontinuierlich) | Soft Bubble Entrances, Scroll-Animationen | Keine außerhalb Theme | 23, 20, 18, 16, 15, 14, 12 | 28, 16, 12 |
| **Menü** (`menu_screen.dart`) | Custom Header | N/A | ListTile Hover/Press States | N/A | Navigation Morphs | Keine außerhalb Theme | 24, 21, 20, 17, 15, 12 | 45, 12 |
| **Einstellungen** (`settings_overlay.dart`) | Custom Sheet-Header mit Schließen-Button | N/A | Toggles, Theme-Vorschau Auswahlen | N/A | BottomSheet Slide-Up | `Colors.transparent` | 22.5, 20, 16, 15, 14, 13, 12 | 75, 45, 28, 22.5, 16, 15, 13, 12, 9 |
| **Streak** (`streak_screen.dart`) | Header mit Flammen-Icon & Streak-Zähler | Kalender-Grid, Wochenziel-Fortschritt | Meilenstein-Freischaltung Badges | N/A | Staggered Grid Entrances | Keine außerhalb Theme | 36, 28, 24, 22, 18 | 45, 36, 28, 24, 22 |

---

## 2. Analyse der Radien, Abstände und Textstile im Pfad-Code

### Häufigste Radien:
- **Klein (`12.0` - `14.0`)**: Chips, Inputs, Inline-Kacheln, Modus-Switches (`mode_toggle.dart`, `path_screen.dart`)
- **Mittel (`16.0` - `18.0`)**: Antwortkacheln, Dialoge, Inhalts-Container (`lesson_screen.dart`, `placement_screen.dart`)
- **Groß (`22.0` - `28.0`)**: BottomSheets, Haupt-Karten, Dialog-Ecken (`path_screen.dart`, `placement_screen.dart`)
- **Pill (`45.0` oder `999.0`)**: Oval-Buttons, TopBar-Kapseln (`app_top_bar.dart`, `expressive_components.dart`)

### Vorschlag für `lib/theme/expressive_metrics.dart`:
```dart
abstract final class ExpressiveMetrics {
  // Eckenradien
  static const double radiusS = 12.0;
  static const double radiusM = 16.0;
  static const double radiusL = 22.0;
  static const double radiusXL = 28.0;
  static const double radiusPill = 45.0;

  static const BorderRadius borderRadiusS = BorderRadius.all(Radius.circular(radiusS));
  static const BorderRadius borderRadiusM = BorderRadius.all(Radius.circular(radiusM));
  static const BorderRadius borderRadiusL = BorderRadius.all(Radius.circular(radiusL));
  static const BorderRadius borderRadiusXL = BorderRadius.all(Radius.circular(radiusXL));
  static const BorderRadius borderRadiusPill = BorderRadius.all(Radius.circular(radiusPill));

  // Abstände / Padding / Margins
  static const double spacingXS = 4.0;
  static const double spacingS = 8.0;
  static const double spacingM = 12.0;
  static const double spacingL = 16.0;
  static const double spacingXL = 24.0;
  static const double spacingXXL = 32.0;

  // Touch-Ziele
  static const double minTouchTarget = 48.0;
}
```

---

## 3. Fundstellen von `Colors.*` außerhalb von `app_theme.dart`

1. **`lib/screens/lesson_screen.dart`**:
   - `Colors.green.shade100` (Zeile 280) — Richtig-Feedback Kachel 🚨
   - `Colors.red.shade100` (Zeile 280) — Falsch-Feedback Kachel 🚨
   - `Colors.amber` (Zeile 741, 755) — Pokal & Stern-Icons auf Abschlussseite 🚨
2. **`lib/screens/placement_screen.dart`**:
   - `Colors.green.shade100`, `Colors.red.shade100` (Zeile 331) — Kachelfarben 🚨
   - `Colors.green` (Zeile 370) — Richtig-Icon 🚨
   - `Colors.red` (Zeile 372) — Falsch-Icon 🚨
3. **`lib/screens/flashcards_screen.dart`**:
   - `Colors.black` (Zeile 1357) — Dunkle Schattenüberlagerung
4. **`lib/screens/quiz_screen.dart`**:
   - `Colors.black` (Zeile 945) — Overlay-Schatten
   - `Colors.transparent` (Zeilen 892, 924) — Rahmenausschluss
5. **`lib/screens/kana_screen.dart`, `path_screen.dart`, `settings_overlay.dart`, `mode_toggle.dart`**:
   - `Colors.transparent` — Zweckmäßige Transparenz-Zuweisungen

---

## 4. Befund-Zusammenfassung & Handlungsschritte

1. **Farbsystem:** Raw `Colors.green`, `Colors.red`, `Colors.amber` in `lesson_screen` und `placement_screen` müssen durch semantische Entsprechungen in `ExpressiveColors` (`know`, `knowContainer`, `practice`, `practiceContainer`, bzw. `success`, `error`) ersetzt werden.
2. **Komponenten:**
   - `PracticeFrame`: Gemeinsames Rahmengerüst mit `WavyProgressIndicator` und fließenden Übergängen.
   - `FeedbackBar`: Untere Rückmeldeleiste mit Haptik und klarer Statusanzeige.
   - `ResultView`: Einheitliche Abschlussseite mit `StaggeredEntrance` und Kennzahlen.
3. **Romaji:** Ersatz des unvollständigen `_toRomaji` in `lesson_screen.dart` und der Logik in `placement.dart` durch einen zentralen Hepburn-Konverter in `lib/kana/romaji.dart`.
4. **Datenanbindung:** Aufruf von `recordPathWordResult` in `LocalLearningStore` aktivieren.

---

## 5. Umsetzungsstand (Dezember 2026)

Alle Befunde aus Abschnitt 4 sind umgesetzt und auf dem Android-Emulator (`Pixel_10_Pro_XL`) gegengeprüft:

- **Farben & Komponenten:** Rohe `Colors.green/red/amber` durch semantische `ExpressiveColors`-Aliase (`success`, `error`, `star`) ersetzt; `PracticeFrame`, `FeedbackBar` und `ResultView` sind die gemeinsamen Bausteine für Lektion, Einstufung und Quiz.
- **Story Mode Übergänge:** `PageMorph` verbindet Chat/Pfad, Pfad ↔ Lektion/Einstufung, Streak-Overlay und den Lektionsabschluss; `PracticeFrame` animiert Schritte mit Slide + Scale + Fade, füllt die verfügbare Fläche und verankert Inhalte oben, damit kürzere Schritte oder der Romaji-Toggle nichts verschieben.
- **Kopfzeile:** `AppTopBar` ist 44 dp hoch (einheitlich 368 × 44), Streak-Pille zentriert, Modus-Switcher mit runderen Ecken; der Pfad nutzt einen opaken Top-Scrim, damit gescrollter Inhalt nicht hinter der schwebenden Leiste hervorschaut.
- **Romaji & Quiz:** Romaji-Toggle ist eine Icon-Pille rechts im `PracticeFrame`-Header (Primary-Highlight aktiv); Quiz-Prompt bleibt oben fixiert; japanische Antwortoptionen werden in Lektion, Einstufung und Quiz über `JapaneseTts` gesprochen (`containsJapanese` verhindert englische/romaji Aussprache).
- **Einstellungen & Lokalisierung:** Einstellungs-Panel hält langen deutschen Text und ausgeklappte API-Felder ohne Überlappung/Overflow aus (Header 56, Panel ab 72, `Expanded`/`Wrap`/`FittedBox`, 48-dp-Ziele); alle 216 zuvor leeren Übersetzungen in allen Sprachen sind gefüllt.
- **Verifikation:** `flutter analyze` ohne Befunde, 287 Tests grün, Emulator-Checks für Deutsch/Englisch, Einstellungen, Story-Mode-Lektion und Romaji-Toggle.
