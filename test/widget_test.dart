// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/chat/streaming_text_controller.dart';
import 'package:tutur_app/widgets/streaming_markdown_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('streaming controller reveals all text and finishes fading', () {
    var now = 0;
    final controller = StreamingTextController(clock: () => now);
    const full = 'Hello **world**\n- 学ぶ 😀 done';

    controller.add(full);
    controller.finish();
    for (var i = 0; i < 600; i++) {
      now += 16000;
      controller.step();
    }

    expect(controller.text, full);
    expect(controller.tailStart(now), full.length);
    expect(controller.alphaAt(0, now), 1);
  });

  test('reveal speed follows the generation speed', () {
    double measure(int charsPerTick) {
      var now = 0;
      final controller = StreamingTextController(clock: () => now);
      for (var i = 0; i < 30; i++) {
        controller.add('x' * charsPerTick);
        for (var j = 0; j < 6; j++) {
          now += 16667; // ~100 ms per tick
          controller.step();
        }
      }
      return controller.charsPerSecond;
    }

    final fast = measure(30);
    final slow = measure(2);
    expect(fast, greaterThan(slow * 3));
    expect(slow, lessThan(40));
  });

  testWidgets('streaming markdown widget renders revealed text', (
    tester,
  ) async {
    var now = 0;
    final controller = StreamingTextController(clock: () => now);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StreamingMarkdownText(controller: controller)),
      ),
    );

    controller.add('# Title\n\nSome **bold** text');
    controller.finish();
    // Drive real frames so the controller and the widget share one clock.
    for (var i = 0; i < 120; i++) {
      now += 16000;
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(controller.text, '# Title\n\nSome **bold** text');
    expect(find.byType(Text), findsWidgets);

    // Remove the listener before disposing so the controller stops scheduling
    // animation frames and the test ends cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    await tester.pump();
  });
}
