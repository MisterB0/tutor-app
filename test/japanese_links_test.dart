import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/japanese_links.dart';

void main() {
  String link(String word) => '[$word](ja:${Uri.encodeComponent(word)})';

  test('only the Japanese becomes tappable', () {
    expect(
      linkJapanese('**猫** means cat: ねこです。'),
      '**${link('猫')}** means cat: ${link('ねこです')}。',
    );
    for (final same in ['Hello', '`猫`', '```\n猫\n```', '[猫](https://a.b)']) {
      expect(linkJapanese(same), same);
    }
  });
}
