// ignore: deprecated_member_use
import 'dart:math' as math;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/feedback_bar.dart';
import 'package:tutor_app/widgets/practice_frame.dart';
import 'package:tutor_app/widgets/result_view.dart';

/// Helper to calculate relative luminance of a [Color]
double _calculateLuminance(Color color) {
  double transform(double channel) {
    final c = channel / 255.0;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = transform(color.r * 255.0);
  final g = transform(color.g * 255.0);
  final b = transform(color.b * 255.0);

  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Helper to calculate contrast ratio between two colors
double _contrastRatio(Color c1, Color c2) {
  final l1 = _calculateLuminance(c1);
  final l2 = _calculateLuminance(c2);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _buildTestApp({
  required Widget child,
  AppThemeId themeId = AppThemeId.sakura,
  Brightness brightness = Brightness.light,
  double textScaleFactor = 1.0,
}) {
  final themeData = AppThemes.build(themeId, brightness);
  return MaterialApp(
    theme: themeData,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScaleFactor)),
      child: child,
    ),
  );
}

void main() {
  group('Phase 1: Semantische Farben und Kontrast', () {
    final themes = [
      AppThemeId.sakura,
      AppThemeId.olive,
      AppThemeId.sea,
    ];
    final brightnesses = [Brightness.light, Brightness.dark];

    for (final themeId in themes) {
      for (final brightness in brightnesses) {
        test('Theme ${themeId.name} ${brightness.name} erfüllt Minimum-Kontrast 4.5:1', () {
          final x = AppThemes.expressiveFor(themeId, brightness);

          // Test aliases
          expect(x.success, equals(x.know));
          expect(x.onSuccess, equals(x.onKnow));
          expect(x.successContainer, equals(x.knowContainer));
          expect(x.error, equals(x.practice));
          expect(x.onError, equals(x.onPractice));
          expect(x.errorContainer, equals(x.practiceContainer));

          // Calculate contrast ratios
          final onSuccessContrast = _contrastRatio(x.onSuccess, x.success);
          final successTextContrast = _contrastRatio(x.success, x.successContainer);
          final onErrorContrast = _contrastRatio(x.onError, x.error);
          final errorTextContrast = _contrastRatio(x.error, x.errorContainer);

          expect(onSuccessContrast, greaterThanOrEqualTo(4.5),
              reason: 'onSuccess auf success in ${themeId.name} ${brightness.name}');
          expect(successTextContrast, greaterThanOrEqualTo(4.5),
              reason: 'success auf successContainer in ${themeId.name} ${brightness.name}');
          expect(onErrorContrast, greaterThanOrEqualTo(4.5),
              reason: 'onError auf error in ${themeId.name} ${brightness.name}');
          expect(errorTextContrast, greaterThanOrEqualTo(4.5),
              reason: 'error auf errorContainer in ${themeId.name} ${brightness.name}');
        });
      }
    }
  });

  group('Phase 1: PracticeFrame Widget Tests', () {
    for (final themeId in AppThemeId.values) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets(
            'PracticeFrame rendert korrekt (${themeId.name}, ${brightness.name}, scale $textScale)',
            (tester) async {
              var closed = false;
              await tester.pumpWidget(
                _buildTestApp(
                  themeId: themeId,
                  brightness: brightness,
                  textScaleFactor: textScale,
                  child: PracticeFrame(
                    progress: 0.5,
                    title: 'Lektion 1',
                    onClose: () => closed = true,
                    headerChips: const [Chip(label: Text('Romaji'))],
                    body: const Center(child: Text('Übungsinhalt')),
                    bottomBar: const SizedBox(height: 50, child: Text('Bottom Bar')),
                  ),
                ),
              );

              expect(find.text('Lektion 1'), findsOneWidget);
              expect(find.text('Übungsinhalt'), findsOneWidget);
              expect(find.text('Bottom Bar'), findsOneWidget);
              expect(find.text('Romaji'), findsOneWidget);

              // Tap close button
              await tester.tap(find.byIcon(Icons.close_rounded));
              expect(closed, isTrue);
            },
          );
        }
      }
    }
  });

  group('Phase 1: PracticeFrame layout stability', () {
    testWidgets('content stays top-aligned when its height changes', (
      tester,
    ) async {
      var tall = true;
      late StateSetter setState;
      await tester.pumpWidget(
        _buildTestApp(
          child: StatefulBuilder(
            builder: (context, setter) {
              setState = setter;
              return PracticeFrame(
                progress: 0.5,
                onClose: () {},
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Headline'),
                      if (tall) const SizedBox(height: 200),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      final before = tester.getTopLeft(find.text('Headline')).dy;
      setState(() => tall = false);
      await tester.pump();
      final after = tester.getTopLeft(find.text('Headline')).dy;
      expect(after, before);
    });

    testWidgets('romaji toggle switches icon when pressed', (tester) async {
      var show = true;
      late StateSetter setState;
      await tester.pumpWidget(
        _buildTestApp(
          child: StatefulBuilder(
            builder: (context, setter) {
              setState = setter;
              return PracticeFrame(
                progress: 0.5,
                onClose: () {},
                showRomaji: show,
                onRomajiToggle: () => setState(() => show = !show),
                body: const SizedBox.expand(),
              );
            },
          ),
        ),
      );
      expect(find.byIcon(Icons.translate_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.translate_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.g_translate_outlined), findsOneWidget);
    });
  });

  group('Phase 1: FeedbackBar Widget Tests', () {
    for (final themeId in AppThemeId.values) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets(
            'FeedbackBar rendert korrekt Correct (${themeId.name}, ${brightness.name}, scale $textScale)',
            (tester) async {
              var continued = false;
              await tester.pumpWidget(
                _buildTestApp(
                  themeId: themeId,
                  brightness: brightness,
                  textScaleFactor: textScale,
                  child: Scaffold(
                    bottomNavigationBar: FeedbackBar(
                      isCorrect: true,
                      onContinue: () => continued = true,
                    ),
                  ),
                ),
              );

              // Test runs under plain MaterialApp (no localization delegate) so
              // context.l10n resolves to English key fallbacks.
              expect(find.text('Correct!'), findsOneWidget);
              expect(find.text('Continue'), findsOneWidget);

              await tester.tap(find.text('Continue'));
              expect(continued, isTrue);
            },
          );

          testWidgets(
            'FeedbackBar rendert korrekt Wrong (${themeId.name}, ${brightness.name}, scale $textScale)',
            (tester) async {
              await tester.pumpWidget(
                _buildTestApp(
                  themeId: themeId,
                  brightness: brightness,
                  textScaleFactor: textScale,
                  child: Scaffold(
                    bottomNavigationBar: FeedbackBar(
                      isCorrect: false,
                      correctAnswerTitle: 'Correct answer',
                      correctAnswerSubtitle: 'きょう (kyou)',
                      onContinue: () {},
                    ),
                  ),
                ),
              );

              expect(find.text('Correct answer'), findsOneWidget);
              expect(find.text('きょう (kyou)'), findsOneWidget);
            },
          );
        }
      }
    }
  });

  group('Phase 1: ResultView Widget Tests', () {
    for (final themeId in AppThemeId.values) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets(
            'ResultView rendert Sterne & Metriken (${themeId.name}, ${brightness.name}, scale $textScale)',
            (tester) async {
              var primaryTapped = false;
              var secondaryTapped = false;

              await tester.pumpWidget(
                _buildTestApp(
                  themeId: themeId,
                  brightness: brightness,
                  textScaleFactor: textScale,
                  child: Scaffold(
                    body: ResultView(
                      title: 'Lektion abgeschlossen!',
                      subtitle: 'Gute Arbeit',
                      stars: 3,
                      metrics: const [
                        ResultMetric(
                          icon: Icons.timer_outlined,
                          value: '1:45',
                          label: 'Zeit',
                        ),
                        ResultMetric(
                          icon: Icons.check_circle_outline,
                          value: '100%',
                          label: 'Genauigkeit',
                        ),
                      ],
                      primaryActionLabel: 'Nächste Lektion',
                      onPrimaryAction: () => primaryTapped = true,
                      secondaryActionLabel: 'Zurück zum Pfad',
                      onSecondaryAction: () => secondaryTapped = true,
                    ),
                  ),
                ),
              );

              await tester.pumpAndSettle();

              expect(find.text('Lektion abgeschlossen!'), findsOneWidget);
              expect(find.text('Gute Arbeit'), findsOneWidget);
              expect(find.text('1:45'), findsOneWidget);

              final primaryFinder = find.text('Nächste Lektion');
              expect(primaryFinder, findsOneWidget);
              await tester.ensureVisible(primaryFinder);
              await tester.tap(primaryFinder);
              expect(primaryTapped, isTrue);

              final secondaryFinder = find.text('Zurück zum Pfad');
              expect(secondaryFinder, findsOneWidget);
              await tester.ensureVisible(secondaryFinder);
              await tester.tap(secondaryFinder);
              expect(secondaryTapped, isTrue);
            },
          );
        }
      }
    }
  });
}
