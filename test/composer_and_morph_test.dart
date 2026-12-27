import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/ai/model_catalog.dart';
import 'package:tutor_app/chat/chat_attachment.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/util/shell_metrics.dart';
import 'package:tutor_app/widgets/bottom_morph.dart';
import 'package:tutor_app/widgets/page_morph.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('composer height grows with the row and the attachment strip', () {
    expect(composerPillHeight(expanded: false, hasAttachments: false), 66);
    expect(composerPillHeight(expanded: true, hasAttachments: false), 84);
    expect(composerPillHeight(expanded: false, hasAttachments: true), 134);
    expect(composerPillHeight(expanded: true, hasAttachments: true), 152);
  });

  group('shell metrics', () {
    test('ignores the non-finite warm-up frame', () {
      expect(shellMetricsForSize(double.nan, 800), isNull);
      expect(shellMetricsForSize(402, double.nan), isNull);
      expect(shellMetricsForSize(double.infinity, 800), isNull);
      expect(shellMetricsForSize(0, 800), isNull);
      expect(shellMetricsForSize(402, -1), isNull);
    });

    test('a phone held upright is the design width', () {
      final metrics = shellMetricsForSize(603, 1200, shortestSide: 603)!;
      // Up to the largest scale, then there is simply more room.
      expect(metrics.scale, ShellMetrics.maxScale);
      expect(
        shellMetricsForSize(412, 900, shortestSide: 412)!.width,
        closeTo(ShellMetrics.pageWidth, 0.001),
      );
    });

    test('sideways and on a tablet the menu gets its own panel', () {
      expect(shellMetricsForSize(892, 412, shortestSide: 412)!.wide, isTrue);
      expect(shellMetricsForSize(1280, 800, shortestSide: 800)!.wide, isTrue);
      expect(shellMetricsForSize(800, 1280, shortestSide: 800)!.wide, isFalse);
    });

    test('the keyboard does not shrink the scale', () {
      expect(
        shellMetricsForSize(892, 150, shortestSide: 412)!.scale,
        shellMetricsForSize(892, 412, shortestSide: 412)!.scale,
      );
    });
  });

  group('composer morph', () {
    late Directory tempDir;
    late ChatAttachment attachment;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tutor_composer_');
      final file = File('${tempDir.path}/thumb.png')
        ..writeAsBytesSync(_onePixelPng);
      attachment = ChatAttachment(path: file.path, name: 'thumb.png');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    Widget harness({
      required TextEditingController controller,
      required bool expanded,
      required bool isMenu,
      required List<ChatAttachment> attachments,
    }) {
      return MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 402,
            height: 860,
            child: BottomMorph(
              isMenu: isMenu,
              settingsOpen: false,
              promptController: controller,
              hasMessages: false,
              onPromptChanged: (_) {},
              promptExpanded: expanded,
              modelOpen: false,
              selectedModel: ModelCatalog.gemma4E4b.id,
              models: const [],
              onToggleFavorite: (_) {},
              downloadStates: const {},
              attachments: attachments,
              onOpenSettings: () {},
              onToggleModel: () {},
              onSelectModel: (_) {},
              onDownloadModel: (_) {},
              onSend: () {},
              isGenerating: false,
              onStop: () {},
              onAddAttachment: () {},
              onRemoveAttachment: (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('growing for a new attachment never overflows', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: false,
          attachments: const [],
        ),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: false,
          attachments: [attachment],
        ),
      );
      // Walk through the height animation frame by frame. Before the overflow
      // fix the input row was laid out inside a 54 px box and threw here.
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Remove thumb.png'), findsOneWidget);
    });

    testWidgets('expanding and shrinking stays inside the pill', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: false,
          attachments: [attachment],
        ),
      );
      await tester.pumpAndSettle();

      for (final expanded in [true, false, true]) {
        await tester.pumpWidget(
          harness(
            controller: controller,
            expanded: expanded,
            isMenu: false,
            attachments: [attachment],
          ),
        );
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
      }
    });

    testWidgets('shrinking into the menu pill clips instead of overflowing', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: true,
          isMenu: false,
          attachments: [attachment],
        ),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: true,
          isMenu: true,
          attachments: [attachment],
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets('the pill morphs from its own rectangle in both directions', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      Rect pill() => tester.getRect(find.byKey(const ValueKey('bottom-pill')));

      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: false,
          attachments: const [],
        ),
      );
      await tester.pumpAndSettle();
      final composerRect = pill();

      // Opening: the pill must start exactly where the composer was, not at
      // the model picker's or the gear's slot.
      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: true,
          attachments: const [],
        ),
      );
      await tester.pump();
      expect(pill(), composerRect);

      await tester.pump(const Duration(milliseconds: 210));
      final halfway = pill();
      expect(halfway.left, greaterThan(composerRect.left));
      expect(halfway.left, lessThan(75));
      expect(halfway.height, lessThan(composerRect.height));

      await tester.pumpAndSettle();
      final menuRect = pill();
      expect(menuRect.left, 75);
      expect(menuRect.height, 45);

      // Closing: the exact reverse, starting from the menu pill's rectangle.
      await tester.pumpWidget(
        harness(
          controller: controller,
          expanded: false,
          isMenu: false,
          attachments: const [],
        ),
      );
      await tester.pump();
      expect(pill(), menuRect);

      await tester.pump(const Duration(milliseconds: 210));
      final backHalfway = pill();
      expect(backHalfway.left, lessThan(menuRect.left));
      expect(backHalfway.left, greaterThan(composerRect.left));

      await tester.pumpAndSettle();
      expect(pill(), composerRect);
    });
  });

  group('page morph', () {
    Widget app(
      Widget child, {
      bool reduceMotion = false,
      bool fadeOutgoing = false,
      bool fadeIncoming = true,
      Color? background,
    }) {
      return MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(402, 860),
            disableAnimations: reduceMotion,
          ),
          child: Scaffold(
            body: SizedBox(
              width: 402,
              height: 860,
              child: PageMorph(
                fadeOutgoing: fadeOutgoing,
                fadeIncoming: fadeIncoming,
                background: background,
                child: child,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('cross-fades the outgoing page into the incoming one', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('a'), color: Colors.red),
          fadeOutgoing: true,
        ),
      );
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('b'), color: Colors.blue),
          fadeOutgoing: true,
        ),
      );

      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('a')), findsOneWidget);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);

      // The pages cross-fade instead of cutting: each page is midway through
      // its own fade while both are mounted.
      double? fadeOf(Key key) {
        double? value;
        tester.element(find.byKey(key)).visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is FadeTransition) {
            value = widget.opacity.value;
            return false;
          }
          return true;
        });
        return value;
      }

      expect(fadeOf(const ValueKey('a')), inExclusiveRange(0, 1));
      expect(fadeOf(const ValueKey('b')), inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('a')), findsNothing);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);
    });

    testWidgets('fades only the incoming page when a background is set', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('a'), color: Colors.red),
          background: Colors.black,
        ),
      );
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('b'), color: Colors.blue),
          background: Colors.black,
        ),
      );

      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('a')), findsOneWidget);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);

      // One full-screen opacity layer instead of two: the outgoing page stays
      // painted underneath and the incoming page fades over it.
      final fades = tester
          .widgetList<FadeTransition>(
            find.descendant(
              of: find.byType(PageMorph),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          // A fully opaque fade paints without a layer.
          .where((opacity) => opacity < 1)
          .toList();
      expect(fades, hasLength(1));
      expect(fades.single, inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('a')), findsNothing);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);
    });

    testWidgets('slides an opaque page without a full-screen fade', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('a'), color: Colors.red),
          background: Colors.black,
          fadeIncoming: false,
        ),
      );
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('b'), color: Colors.blue),
          background: Colors.black,
          fadeIncoming: false,
        ),
      );

      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('a')), findsOneWidget);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);

      // No opacity layer at all: the pages stay opaque and only move.
      final fades = tester
          .widgetList<FadeTransition>(
            find.descendant(
              of: find.byType(PageMorph),
              matching: find.byType(FadeTransition),
            ),
          )
          .where((fade) => fade.opacity.value < 1);
      expect(fades, isEmpty);

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('a')), findsNothing);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);
    });

    testWidgets('switches immediately when animations are disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('a'), color: Colors.red),
          reduceMotion: true,
        ),
      );
      await tester.pumpWidget(
        app(
          const ColoredBox(key: ValueKey('b'), color: Colors.blue),
          reduceMotion: true,
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('a')), findsNothing);
      expect(find.byKey(const ValueKey('b')), findsOneWidget);
    });
  });
}

const _onePixelPng = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
