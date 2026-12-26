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
    final written = [for (var i = 5; i <= 14; i++) 'u$i'];
    List<String> first(List<String> ids) => [
      ...basics,
      ...ids,
      ...written.where((id) => !ids.contains(id)),
    ];
    expect(order('travel to Japan'), first(['u8', 'u5', 'u6', 'u11']));
    expect(order('food'), first(['u6', 'u5']));
    expect(order('Ich will Anime verstehen'), first(['u7', 'u13', 'u10']));
    expect(order('my family'), first(['u9']));
    expect(order(''), first([]));
    expect(orderForGoal(curriculum, 'travel').units.map((u) => u.order), [
      for (var i = 1; i <= 14; i++) i,
    ]);
  });
}
