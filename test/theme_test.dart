import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:tutor_app/ai/model_catalog.dart';
import 'package:tutor_app/l10n/app_localizations.dart';
import 'package:tutor_app/screens/chat_screen.dart';
import 'package:tutor_app/screens/menu_screen.dart';
import 'package:tutor_app/screens/settings_overlay.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/app_top_bar.dart';
import 'package:tutor_app/widgets/expressive_components.dart';
import 'package:tutor_app/widgets/expressive_progress.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

SettingsOverlay _settings({
  List<ModelDescriptor> models = const [],
  Future<void> Function({required bool keepModels})? onResetApp,
}) => SettingsOverlay(
  onResetApp: onResetApp,
  externalApiEnabled: false,
  streakEnabled: true,
  wifiEnabled: false,
  systemPromptCustomized: false,
  systemPrompt: '',
  installedModels: models,
  selectedTheme: AppThemeId.sakura,
  appearance: AppAppearance.system,
  onClose: () {},
  onExternalApiChanged: (_) {},
  onStreakChanged: (_) {},
  onWifiChanged: (_) {},
  onMessage: (_) {},
  onThemeSelected: (_) {},
  onAppearanceSelected: (_) {},
  onSaveSystemPrompt: (_) {},
  onResetSystemPrompt: () {},
  onDeleteModel: (_) {},
  onRestartOnboarding: () {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('theme variants', () {
    for (final id in AppThemeId.values) {
      for (final brightness in Brightness.values) {
        test('${id.name} ${brightness.name} is readable', () {
          final theme = AppThemes.build(id, brightness);
          final scheme = theme.colorScheme;
          final x = theme.extension<ExpressiveColors>()!;

          expect(theme.brightness, AppThemes.brightnessOf(id, brightness));
          expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
          expect(
            contrast(scheme.onSecondary, scheme.secondary),
            greaterThan(4.5),
          );
          expect(contrast(scheme.primary, scheme.surface), greaterThan(4.5));
          expect(contrast(scheme.onSurface, scheme.surface), greaterThan(4.5));
          expect(
            contrast(scheme.onSurfaceVariant, scheme.surface),
            greaterThan(4.5),
          );
          expect(contrast(x.ink, x.tile), greaterThan(4.5));
          expect(contrast(x.ink, x.tileAlt), greaterThan(4.5));
          expect(contrast(x.cardBackText, x.cardBack), greaterThan(4.5));

          // Theme preview tiles put the palette ink on the palette background.
          final palette = AppThemes.palette(id, brightness);
          expect(contrast(palette.ink, palette.background), greaterThan(4.5));
          expect(
            contrast(palette.onPrimary, palette.primary),
            greaterThan(4.5),
          );
          expect(contrast(x.onKnow, x.know), greaterThan(4.5));
          expect(contrast(x.know, x.knowContainer), greaterThan(4.5));
          expect(contrast(x.onPractice, x.practice), greaterThan(4.5));
          expect(contrast(x.practice, x.practiceContainer), greaterThan(4.5));
        });
      }
    }

    test('stored names map back to themes', () {
      expect(AppThemes.fromName('olive'), AppThemeId.olive);
      expect(AppThemes.fromName('sea'), AppThemeId.sea);
      expect(AppThemes.fromName('unknown'), AppThemeId.sakura);
      expect(AppThemes.fromName(null), AppThemeId.sakura);
    });

    test('stored appearance maps back to modes', () {
      expect(AppThemes.appearanceFromName('light'), AppAppearance.light);
      expect(AppThemes.appearanceFromName('dark'), AppAppearance.dark);
      expect(AppThemes.appearanceFromName('unknown'), AppAppearance.system);
      expect(AppThemes.appearanceFromName(null), AppAppearance.system);
      expect(AppAppearance.dark.mode, ThemeMode.dark);
      expect(AppAppearance.light.mode, ThemeMode.light);
      expect(AppAppearance.system.mode, ThemeMode.system);
    });

    test('light and dark differ', () {
      // OLED and custom look the same in both.
      for (final id in AppThemeId.values) {
        if (id == AppThemeId.oled || id == AppThemeId.custom) continue;
        final light = AppThemes.build(id, Brightness.light).colorScheme;
        final dark = AppThemes.build(id, Brightness.dark).colorScheme;
        expect(light.surface, isNot(dark.surface));
      }
    });
  });

  group('ThemeController', () {
    test('select changes the theme and notifies', () async {
      final controller = ThemeController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      expect(controller.id, AppThemeId.sakura);
      await controller.select(AppThemeId.sea);

      expect(controller.id, AppThemeId.sea);
      expect(notifications, 1);
      expect(
        controller.dark.colorScheme.surface,
        AppThemes.build(AppThemeId.sea, Brightness.dark).colorScheme.surface,
      );

      // Selecting the same theme again does nothing.
      await controller.select(AppThemeId.sea);
      expect(notifications, 1);
    });

    test('appearance changes the theme mode and notifies', () async {
      final controller = ThemeController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      expect(controller.appearance, AppAppearance.system);
      expect(controller.mode, ThemeMode.system);

      await controller.selectAppearance(AppAppearance.dark);
      expect(controller.appearance, AppAppearance.dark);
      expect(controller.mode, ThemeMode.dark);
      expect(notifications, 1);

      await controller.selectAppearance(AppAppearance.dark);
      expect(notifications, 1);
    });
  });

  group('screen previews', () {
    for (final id in AppThemeId.values) {
      for (final brightness in Brightness.values) {
        testWidgets('menu renders ${id.name} ${brightness.name}', (
          tester,
        ) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppThemes.build(id, brightness),
              home: Scaffold(
                body: Stack(
                  children: [
                    MenuScreen(
                      onClose: () {},
                      onSelect: (_) {},
                      pastChats: const [],
                      onOpenChat: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('New Chat'), findsOneWidget);
          expect(find.text('Past Chats'), findsOneWidget);
        });

        testWidgets('chat renders ${id.name} ${brightness.name}', (
          tester,
        ) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppThemes.build(id, brightness),
              home: Scaffold(
                body: ChatScreen(
                  designHeight: 860,
                  onOpenStudySet: (_, _) {},
                  messages: const [],
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Let’s learn!'), findsOneWidget);
        });

        testWidgets('settings renders ${id.name} ${brightness.name}', (
          tester,
        ) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppThemes.build(id, brightness),
              home: Scaffold(
                body: SettingsOverlay(
                  externalApiEnabled: false,
                  streakEnabled: true,
                  wifiEnabled: false,
                  systemPromptCustomized: false,
                  systemPrompt: '',
                  installedModels: const [],
                  selectedTheme: id,
                  appearance: AppAppearance.system,
                  onClose: () {},
                  onExternalApiChanged: (_) {},
                  onStreakChanged: (_) {},
                  onWifiChanged: (_) {},
                  onMessage: (_) {},
                  onThemeSelected: (_) {},
                  onAppearanceSelected: (_) {},
                  onSaveSystemPrompt: (_) {},
                  onResetSystemPrompt: () {},
                  onDeleteModel: (_) {},
                  onRestartOnboarding: () {},
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Themes'), findsOneWidget);
          expect(find.text('System'), findsOneWidget);
          expect(find.text('Sakura'), findsOneWidget);
          expect(find.text('Olive'), findsOneWidget);
          expect(find.text('Sea'), findsOneWidget);
        });
      }
    }
  });

  group('themed widgets', () {
    for (final id in AppThemeId.values) {
      for (final brightness in Brightness.values) {
        testWidgets('${id.name} ${brightness.name} renders', (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppThemes.build(id, brightness),
              home: Builder(
                builder: (context) {
                  final x = ExpressiveColors.of(context);
                  return Scaffold(
                    body: Column(
                      children: [
                        ExpressiveStatTile(
                          icon: Icons.check,
                          value: 7,
                          label: 'Known',
                          background: x.knowContainer,
                          foreground: x.know,
                        ),
                        ProgressRing(
                          value: 0.5,
                          size: 80,
                          color: Theme.of(context).colorScheme.primary,
                          trackColor: x.tile,
                        ),
                        FilledButton(
                          onPressed: () {},
                          style: expressivePrimaryButton(context),
                          child: const Text('Go'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('7'), findsOneWidget);
          expect(find.text('Go'), findsOneWidget);
        });
      }
    }
  });

  testWidgets('the settings bar lies exactly on the menu bar', (tester) async {
    Future<(Rect, Offset)> bar(Widget page) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: Scaffold(body: page),
        ),
      );
      await tester.pump();
      final title = find.byType(PageTitleBar);
      final box = find.descendant(
        of: title,
        matching: find.byType(DecoratedBox),
      );
      return (
        tester.getRect(box.first),
        tester.getCenter(find.byIcon(Icons.close_rounded)),
      );
    }

    final menu = await bar(
      MenuScreen(
        onClose: () {},
        onSelect: (_) {},
        pastChats: const [],
        onOpenChat: (_) {},
      ),
    );
    final settings = await bar(_settings());
    expect(settings, menu);
    final (rect, close) = menu;
    expect(close.dy, rect.center.dy);
    expect(rect.right - close.dx, rect.height / 2);
  });

  testWidgets('the reset asks whether to keep the models', (tester) async {
    for (final (answer, expected) in [
      ('Keep models', true),
      ('Delete everything', false),
      ('Cancel', null),
    ]) {
      bool? kept;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: Scaffold(
            body: _settings(
              models: [ModelCatalog.gemma4E2b],
              onResetApp: ({required keepModels}) async => kept = keepModels,
            ),
          ),
        ),
      );
      final button = find.text('Hold for 3 Sec.');
      await tester.ensureVisible(button);
      final hold = await tester.startGesture(tester.getCenter(button));
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      await hold.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      expect(kept, expected);
    }
  });

  testWidgets('the external API row scrolls with the other settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(body: _settings()),
      ),
    );
    await tester.pump();
    final api = find.text('Use External AI API');
    final before = tester.getTopLeft(api).dy;
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -120),
    );
    await tester.pump();
    expect(tester.getTopLeft(api).dy, lessThan(before));
  });

  testWidgets('the due badge sits at the right edge without covering text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: const Locale('de'),
            delegates: const [AppLocalizations.delegate],
            child: Scaffold(
              body: MenuScreen(
                onClose: () {},
                onSelect: (_) {},
                pastChats: const [],
                onOpenChat: (_) {},
                dueCount: 128,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final label = tester.getRect(find.text('Karteikarten'));
    final badge = tester.getRect(
      find
          .ancestor(
            of: find.text('128 fällig'),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(badge.right, 402 - AppTopBar.sideInset);
    expect(badge.left, greaterThan(label.right));
  });

  testWidgets('settings rows fit with the API fields expanded', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: SettingsOverlay(
            externalApiEnabled: true,
            streakEnabled: true,
            wifiEnabled: false,
            systemPromptCustomized: false,
            systemPrompt: '',
            installedModels: const [],
            selectedTheme: AppThemeId.sakura,
            appearance: AppAppearance.system,
            onClose: () {},
            onExternalApiChanged: (_) {},
            onStreakChanged: (_) {},
            onWifiChanged: (_) {},
            onMessage: (_) {},
            onThemeSelected: (_) {},
            onAppearanceSelected: (_) {},
            onSaveSystemPrompt: (_) {},
            onResetSystemPrompt: () {},
            onDeleteModel: (_) {},
            onRestartOnboarding: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    // Overflowing rows or a label running under a toggle would fail the test.
    expect(find.text('Download over Wi-Fi only'), findsOneWidget);
    expect(find.text('Manage Models (0)'), findsOneWidget);
    expect(find.text('Haptic Feedback'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
  });

  testWidgets('settings fit long German labels and expanded API fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: const Locale('de'),
            delegates: const [
              AppLocalizations.delegate,
              // ignore: deprecated_member_use
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              // ignore: deprecated_member_use
              GlobalCupertinoLocalizations.delegate,
            ],
            child: Scaffold(
              body: SettingsOverlay(
                externalApiEnabled: true,
                streakEnabled: true,
                wifiEnabled: false,
                systemPromptCustomized: false,
                systemPrompt: '',
                installedModels: const [],
                selectedTheme: AppThemeId.sakura,
                appearance: AppAppearance.system,
                onClose: () {},
                onExternalApiChanged: (_) {},
                onStreakChanged: (_) {},
                onWifiChanged: (_) {},
                onMessage: (_) {},
                onThemeSelected: (_) {},
                onAppearanceSelected: (_) {},
                onSaveSystemPrompt: (_) {},
                onResetSystemPrompt: () {},
                onDeleteModel: (_) {},
                onRestartOnboarding: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Designs'), findsOneWidget);
    expect(find.text('Externe KI-API verwenden'), findsOneWidget);
    expect(find.text('Nur über WLAN herunterladen'), findsOneWidget);
  });

  testWidgets('system prompt dialog survives a theme change while closing', (
    tester,
  ) async {
    final controller = ThemeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => MaterialApp(
          theme: controller.light,
          darkTheme: controller.dark,
          themeMode: controller.mode,
          home: Scaffold(
            body: SettingsOverlay(
              externalApiEnabled: false,
              streakEnabled: true,
              wifiEnabled: false,
              systemPromptCustomized: false,
              systemPrompt: 'A custom system prompt that is long enough.',
              installedModels: const [],
              selectedTheme: controller.id,
              appearance: controller.appearance,
              onClose: () {},
              onExternalApiChanged: (_) {},
              onStreakChanged: (_) {},
              onWifiChanged: (_) {},
              onMessage: (_) {},
              onThemeSelected: (_) {},
              onAppearanceSelected: (_) {},
              onSaveSystemPrompt: (_) {},
              onResetSystemPrompt: () {},
              onDeleteModel: (_) {},
              onRestartOnboarding: () {},
            ),
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('System Prompt'));
    await tester.tap(find.text('System Prompt'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    // Pop the dialog, then rebuild the theme while its exit animation is
    // still running. The dialog's controller must stay valid until then.
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await controller.select(AppThemeId.sea);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsNothing);
  });
}
