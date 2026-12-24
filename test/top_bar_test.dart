import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/ai/external_api.dart';
import 'package:tutor_app/ai/model_catalog.dart';
import 'package:tutor_app/path/path_settings.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/util/app_info.dart';
import 'package:tutor_app/util/problem.dart';
import 'package:tutor_app/widgets/app_top_bar.dart';
import 'package:tutor_app/widgets/bubble_reveal.dart';
import 'package:tutor_app/widgets/mode_toggle.dart';
import 'package:tutor_app/widgets/page_morph.dart';

Widget _bar({
  HomeMode mode = HomeMode.chat,
  bool streakOpen = false,
  VoidCallback? onCloseStreak,
}) => MaterialApp(
  theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 370,
        child: AppTopBar(
          mode: mode,
          streakCount: 5,
          streakOpen: streakOpen,
          onOpenMenu: () {},
          onOpenStreak: () {},
          onCloseStreak: onCloseStreak ?? () {},
          onModeChanged: (_) {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('the switch slides in place when the mode changes', (
    tester,
  ) async {
    await tester.pumpWidget(_bar());
    await tester.pumpAndSettle();
    final toggle = tester.element(find.byType(ModeToggle));
    final chat = tester.getSize(find.byType(ModeToggle));
    await tester.pumpWidget(_bar(mode: HomeMode.path));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.element(find.byType(ModeToggle)), same(toggle));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ModeToggle)), chat);
  });

  testWidgets('the streak bubble has an even gap to the bar', (tester) async {
    await tester.pumpWidget(_bar());
    final bar = tester.getRect(find.byType(AppTopBar));
    final bubble = tester.getRect(
      find
          .ancestor(of: find.text('5'), matching: find.byType(DecoratedBox))
          .first,
    );
    expect(bubble.top - bar.top, AppTopBar.bubbleInset);
    expect(bar.bottom - bubble.bottom, AppTopBar.bubbleInset);
    expect(bar.right - bubble.right, AppTopBar.bubbleInset);
    // The streak page grows out of exactly this bubble.
    final origin = AppTopBar.streakBubbleRect(const Size(402, 860));
    expect(origin.size, bubble.size);
  });

  testWidgets('an open streak page turns the bar into its header', (
    tester,
  ) async {
    var closed = 0;
    await tester.pumpWidget(_bar());
    await tester.pumpWidget(
      _bar(streakOpen: true, onCloseStreak: () => closed++),
    );
    await tester.pumpAndSettle();
    expect(find.text('Streak'), findsOneWidget);
    expect(find.byType(ModeToggle), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.tap(find.text('5'));
    expect(closed, 2);
  });

  testWidgets('the bubble page opens, closes and is removed', (tester) async {
    Widget page(Widget? child) => MaterialApp(
      home: BubbleReveal(
        origin: AppTopBar.streakBubbleRect,
        color: Colors.black,
        child: child,
      ),
    );
    await tester.pumpWidget(page(null));
    await tester.pumpWidget(page(const Text('page')));
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    await tester.pumpWidget(page(null));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('page'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('page'), findsNothing);
  });

  testWidgets('a page keeps its state while it slides out', (tester) async {
    Widget page(int index) => MaterialApp(
      home: PageMorph(
        background: Colors.white,
        child: ListView(
          key: ValueKey(index),
          children: [
            for (var row = 0; row < 60; row++)
              SizedBox(height: 50, child: Text('$index-$row')),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page(0));
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final element = tester.element(find.byKey(const ValueKey(0)));
    await tester.pumpWidget(page(1));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.element(find.byKey(const ValueKey(0))), same(element));
    expect(find.text('0-0'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(0)), findsNothing);
  });

  test('errors are explained without technical text', () {
    final problem = describeProblem(
      PlatformException(
        code: 'model_load_failed',
        message: 'Failed to create engine: UNKNOWN: executor.cc:236',
      ),
    );
    expect(problem.message, 'The model could not be started on this device.');
    expect(problem.details, contains('executor.cc:236'));
    expect(
      describeProblem(
        PlatformException(
          code: 'model_load_failed',
          message: 'RESOURCE_EXHAUSTED: buffer',
        ),
      ).message,
      contains('memory'),
    );
    expect(
      describeProblem(
        PlatformException(
          code: 'model_load_failed',
          message: 'Offset (143753216) is greater than file size (27462977).',
        ),
      ).message,
      contains('incomplete'),
    );
    expect(describeProblem(const NoModelReadyException()).details, isNull);
    expect(describeProblem(ExternalApiException.rejected).details, isNull);
    expect(describeProblem(StateError('x')).message, 'Something went wrong.');
  });

  test('model downloads are fixed to one version of the file', () {
    for (final model in ModelCatalog.all) {
      expect(model.revision, matches(RegExp(r'^[0-9a-f]{40}$')));
      expect(model.downloadUri.path, contains('/resolve/${model.revision}/'));
      expect(model.downloadUri.path, endsWith('.litertlm'));
    }
  });

  test('the version in the settings matches pubspec.yaml', () {
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(appVersion, startsWith('$version'));
  });

  group('AppTopBar & ModeToggle Responsiveness Tests', () {
    testWidgets('renders cleanly at 320 dp width with textScaleFactor 1.0 and 2.0', (tester) async {
      for (final textScale in [1.0, 2.0]) {
        var menuOpened = false;
        var streakOpened = false;
        HomeMode? selectedMode;

        tester.view.physicalSize = Size(320 * tester.view.devicePixelRatio, 600 * tester.view.devicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 600),
                textScaler: TextScaler.linear(textScale),
              ),
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SizedBox(
                      width: 320,
                      child: AppTopBar(
                        mode: HomeMode.chat,
                        streakCount: 5,
                        onOpenMenu: () => menuOpened = true,
                        onOpenStreak: () => streakOpened = true,
                        onCloseStreak: () {},
                        onModeChanged: (mode) => selectedMode = mode,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Verify no overflow errors occurred
        expect(tester.takeException(), isNull);

        // Verify elements rendered
        expect(find.text('5'), findsOneWidget);

        // Tap menu
        await tester.tap(find.byType(GestureDetector).first);
        expect(menuOpened, isTrue);

        // Tap streak
        await tester.tap(find.text('5'));
        expect(streakOpened, isTrue);

        // Tap Path mode segment
        await tester.tap(find.text('Path'));
        expect(selectedMode, equals(HomeMode.path));

        addTearDown(tester.view.resetPhysicalSize);
      }
    });
  });
}
