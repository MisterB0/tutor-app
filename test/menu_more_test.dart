// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/screens/menu_screen.dart';
import 'package:tutor_app/screens/statistics_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('More folds out the statistics', (tester) async {
    final selected = <String>[];
    await tester.pumpWidget(
      _wrap(
        MenuScreen(
          onClose: () {},
          onSelect: selected.add,
          pastChats: const [],
          onOpenChat: (_) {},
        ),
      ),
    );
    final past = tester.getTopLeft(find.text('Past Chats')).dy;
    await tester.tap(find.text('Statistics'), warnIfMissed: false);
    expect(selected, isEmpty);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Past Chats')).dy, past + 38);
    await tester.tap(find.text('Statistics'));
    expect(selected, ['statistics']);
  });

  testWidgets('the statistics page opens before the path has loaded', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        StatisticsScreen(curriculum: null, snapshot: null, onClose: () {}),
      ),
    );
    expect(find.text('Statistics'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
