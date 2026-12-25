import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_order.dart';

void main() {
  final curriculum = Curriculum.parse(
    File('assets/path/curriculum.json').readAsStringSync(),
  );
  List<String> order(String goal) => [
    for (final unit in orderForGoal(curriculum, goal).units) unit.id,
  ];
  const basics = ['u1', 'u2', 'u3', 'u4'];

  test('the goal brings its units forward and the basics stay first', () {
    expect(order('travel to Japan'), [...basics, 'u8', 'u5', 'u6', 'u7']);
    expect(order('food'), [...basics, 'u6', 'u5', 'u7', 'u8']);
    expect(order('Ich will Anime verstehen'), [
      ...basics,
      'u7',
      'u5',
      'u6',
      'u8',
    ]);
    expect(order(''), [...basics, 'u5', 'u6', 'u7', 'u8']);
    expect(orderForGoal(curriculum, 'travel').units.map((u) => u.order), [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
    ]);
  });
}
