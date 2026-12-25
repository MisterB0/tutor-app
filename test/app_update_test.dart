import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/update/app_update.dart';

void main() {
  const release =
      '{"tag_name":"v1.10.0","assets":[{"name":"tutor-app-v1.10.0.apk",'
      '"size":5,"browser_download_url":"https://example.invalid/a.apk"}]}';

  test('only a newer release with an APK is offered', () {
    expect(AppUpdate.parse(release, current: '1.9.9')!.version, '1.10.0');
    expect(AppUpdate.parse(release, current: '1.10.0'), isNull);
    expect(AppUpdate.parse(release, current: '2.0.0'), isNull);
    expect(AppUpdate.parse('{"message":"rate limited"}'), isNull);
  });
}
