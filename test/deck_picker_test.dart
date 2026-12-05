// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/theme/app_theme.dart';
import 'package:tutur_app/widgets/deck_picker_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<DeckPickerResult?> openSheet(
    WidgetTester tester,
    List<DeckChoice> decks,
  ) async {
    DeckPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showModalBottomSheet<DeckPickerResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => DeckPickerSheet(decks: decks),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('lists decks with their card counts', (tester) async {
    await openSheet(tester, const [
      DeckChoice(id: 'set-1', title: 'JLPT N5 basics', cardCount: 4),
      DeckChoice(id: 'set-2', title: 'Everyday verbs', cardCount: 1),
    ]);

    expect(find.text('Add to deck'), findsOneWidget);
    expect(find.text('JLPT N5 basics'), findsOneWidget);
    expect(find.text('4 cards'), findsOneWidget);
    expect(find.text('1 card'), findsOneWidget);
  });

  testWidgets('tapping a deck returns it', (tester) async {
    DeckPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showModalBottomSheet<DeckPickerResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const DeckPickerSheet(
                      decks: [
                        DeckChoice(
                          id: 'set-1',
                          title: 'JLPT N5 basics',
                          cardCount: 4,
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JLPT N5 basics'));
    await tester.pumpAndSettle();

    expect(result?.deck?.id, 'set-1');
    expect(result?.newTitle, isNull);
  });

  testWidgets('creates a deck from a typed name', (tester) async {
    DeckPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showModalBottomSheet<DeckPickerResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const DeckPickerSheet(decks: []),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.text('Create your first deck and this word becomes its first card.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'My deck');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(result?.newTitle, 'My deck');
    expect(result?.deck, isNull);
  });

  testWidgets('an empty name keeps the sheet open', (tester) async {
    await openSheet(tester, const []);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Add to deck'), findsOneWidget);
  });
}
