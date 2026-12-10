import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/util/japanese_tts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('app.tutur/tts');

  group('JapaneseTts Utility', () {
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'speak') {
          final text = call.arguments['text'] as String?;
          if (text == 'invalid') return false;
          return true;
        } else if (call.method == 'isAvailable') {
          return true;
        } else if (call.method == 'stop') {
          return null;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('speak sends Japanese text to platform channel', () async {
      final success = await JapaneseTts.instance.speak('こんにちは');

      expect(success, isTrue);
      expect(calls.length, equals(1));
      expect(calls.first.method, equals('speak'));
      expect(calls.first.arguments, equals({'text': 'こんにちは'}));
    });

    test('speak rejects empty text without calling channel', () async {
      final success = await JapaneseTts.instance.speak('   ');

      expect(success, isFalse);
      expect(calls, isEmpty);
    });

    test('isAvailable queries platform channel', () async {
      final available = await JapaneseTts.instance.isAvailable();

      expect(available, isTrue);
      expect(calls.length, equals(1));
      expect(calls.first.method, equals('isAvailable'));
    });

    test('stop invokes platform channel stop method', () async {
      await JapaneseTts.instance.stop();

      expect(calls.length, equals(1));
      expect(calls.first.method, equals('stop'));
    });
  });
}
