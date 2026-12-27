// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/ai/local_model_runtime.dart';
import 'package:tutor_app/screens/model_download_screen.dart';

void main() {
  testWidgets('shows progress, and offers to resume a stopped download', (
    tester,
  ) async {
    var retries = 0;
    Future<void> pump(ModelDownloadStatus status) => tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ModelDownloadScreen(
            modelName: 'Gemma',
            event: ModelDownloadEvent(
              modelId: 'm',
              status: status,
              bytesDownloaded: 1 << 30,
              totalBytes: 4 << 30,
            ),
            wifiOnly: true,
            onWifiOnlyChanged: (_) {},
            onRetry: () => retries++,
            onChooseOther: () {},
          ),
        ),
      ),
    );

    await pump(ModelDownloadStatus.progress);
    expect(find.text('25 % · 1.0 / 4.0 GB'), findsOneWidget);
    expect(find.text('Resume download'), findsNothing);

    await pump(ModelDownloadStatus.failed);
    await tester.tap(find.text('Resume download'));
    expect(retries, 1);

    await pump(ModelDownloadStatus.completed);
    await tester.pumpAndSettle();
    expect(find.text('Gemma is ready to use.'), findsOneWidget);
  });
}
