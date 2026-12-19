// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/path/path_settings.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/app_top_bar.dart';

void main() {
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
