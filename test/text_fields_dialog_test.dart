// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/widgets/text_fields_dialog.dart';

void main() {
  testWidgets('saving needs every field and returns the trimmed texts', (
    tester,
  ) async {
    List<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showTextFieldsDialog(
              context,
              title: 'Add card',
              labels: ['Front side', 'Back side'],
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, ' ねこ ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Add card'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Katze');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, ['ねこ', 'Katze']);
  });
}
