// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/l10n/app_localizations.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/model_setup_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpLauncher(
    WidgetTester tester, {
    required VoidCallback onInstall,
    required ThemeData theme,
    Key? appKey,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        key: appKey,
        theme: theme,
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () =>
                    showModelSetupDialog(context, onInstall: onInstall),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('model setup dialog renders in every theme', (tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final id in AppThemeId.values) {
      for (final brightness in Brightness.values) {
        await pumpLauncher(
          tester,
          onInstall: () {},
          theme: AppThemes.build(id, brightness),
          appKey: ValueKey('${id.name}-${brightness.name}'),
        );

        expect(find.text('Install a model'), findsOneWidget);
        expect(find.textContaining('One download unlocks'), findsOneWidget);
        expect(find.text('Chat'), findsOneWidget);
        expect(find.text('Quizzes'), findsOneWidget);
        expect(find.text('Flashcards'), findsOneWidget);
        expect(find.text('Open model picker'), findsOneWidget);
        expect(find.text('Not now'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('model setup dialog actions close and open the picker', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final theme = AppThemes.build(AppThemeId.sakura, Brightness.light);
    var installs = 0;

    await pumpLauncher(
      tester,
      onInstall: () => installs++,
      theme: theme,
      appKey: const ValueKey('actions'),
    );
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Install a model'), findsNothing);
    expect(installs, 0);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open model picker'));
    await tester.pumpAndSettle();
    expect(find.text('Install a model'), findsNothing);
    expect(installs, 1);
    expect(tester.takeException(), isNull);
  });
}
