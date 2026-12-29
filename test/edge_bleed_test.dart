// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/edge_bleed.dart';

void main() {
  testWidgets('a list reaches the edge, its end stays above the bar', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Future<void> show(double bar) => tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: ScreenEdges(
          insets: EdgeInsets.only(bottom: bar),
          child: Padding(
            padding: EdgeInsets.only(bottom: bar),
            child: EdgeBleed(
              builder: (context, bottom) => SingleChildScrollView(
                controller: scroll,
                padding: EdgeInsets.only(bottom: bottom),
                child: const SizedBox(key: ValueKey('page'), height: 2000),
              ),
            ),
          ),
        ),
      ),
    );

    await show(24);
    expect(tester.getRect(find.byType(SingleChildScrollView)).bottom, 600);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(tester.getRect(find.byKey(const ValueKey('page'))).bottom, 576);

    // The keyboard takes the bar away. The page must not lose its place.
    scroll.jumpTo(300);
    await show(0);
    expect(scroll.offset, 300);
    expect(tester.getRect(find.byType(SingleChildScrollView)).bottom, 600);
  });
}
