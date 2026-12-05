// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/widgets/chat_history_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const shareChannel = MethodChannel('app.tutur/share');

  late List<Map<String, Object?>> chats;
  late List<String> deleted;
  late List<String> searched;

  setUp(() {
    chats = [
      {
        'id': '1',
        'title': 'Kanji practice',
        'updated_at': DateTime(2026, 1, 2, 9, 30).millisecondsSinceEpoch,
      },
      {
        'id': '2',
        'title': 'Travel phrases',
        'updated_at': DateTime(2026, 1, 1, 18, 5).millisecondsSinceEpoch,
      },
    ];
    deleted = [];
    searched = [];
  });

  Future<List<Map<String, Object?>>> loadChats(String query) async {
    searched.add(query);
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return List.of(chats);
    return [
      for (final chat in chats)
        if ('${chat['title']}'.toLowerCase().contains(needle)) chat,
    ];
  }

  Future<List<Map<String, Object?>>> loadMessages(String id) async => [
    {'role': 'user', 'content': 'Hello'},
    {'role': 'assistant', 'content': 'こんにちは'},
  ];

  Future<void> deleteChat(String id) async {
    deleted.add(id);
    chats.removeWhere((chat) => chat['id'] == id);
  }

  Widget host({
    ValueChanged<String>? onOpen,
    ValueChanged<String>? onDeleted,
    ValueChanged<String>? onMessage,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ChatHistorySheet(
          loadChats: loadChats,
          loadMessages: loadMessages,
          deleteChat: deleteChat,
          onOpen: onOpen ?? (_) {},
          onDeleted: onDeleted ?? (_) {},
          onMessage: onMessage ?? (_) {},
        ),
      ),
    );
  }

  testWidgets('lists chats and filters them while typing', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.text('Kanji practice'), findsOneWidget);
    expect(find.text('Travel phrases'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'kanji');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();

    expect(find.text('Kanji practice'), findsOneWidget);
    expect(find.text('Travel phrases'), findsNothing);
    expect(searched.last, 'kanji');
  });

  testWidgets('deletes a chat after confirmation', (tester) async {
    final deletedIds = <String>[];
    final notices = <String>[];
    await tester.pumpWidget(
      host(onDeleted: deletedIds.add, onMessage: notices.add),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete chat').first);
    await tester.pumpAndSettle();
    expect(find.text('Delete “Kanji practice”?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(deleted, ['1']);
    expect(deletedIds, ['1']);
    expect(notices, ['Chat deleted.']);
    expect(find.text('Kanji practice'), findsNothing);
    expect(find.text('Travel phrases'), findsOneWidget);
  });

  testWidgets('opens the native share sheet when exporting', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(shareChannel, (call) async {
          calls.add(call);
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(shareChannel, null);
    });

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Export chat').first);
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'shareText');
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['title'], 'Kanji practice');
    final text = args['text'] as String;
    expect(text, contains('# Kanji practice'));
    expect(text, contains('**You:** Hello'));
    expect(text, contains('**Tutor:** こんにちは'));
  });
}
