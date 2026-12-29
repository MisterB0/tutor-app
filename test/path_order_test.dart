import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_order.dart';
import 'package:tutor_app/path/path_planner.dart';

void main() {
  final curriculum = Curriculum.parse(
    File('assets/path/curriculum.json').readAsStringSync(),
  );
  List<String> order(String goal) => [
    for (final unit in orderForGoal(curriculum, goal).units) unit.id,
  ];
  const basics = ['u1', 'u2', 'u3', 'u4'];

  test('the courses without kana follow the goal too', () {
    final korean = Curriculum.parse(
      File('assets/path/curriculum_ko.json').readAsStringSync(),
    );
    final ids = [
      for (final unit in orderForGoal(korean, 'travel').units) unit.id,
    ];
    expect(ids.take(6), ['ko1', 'ko2', 'ko7', 'ko13', 'ko14', 'ko3']);
    final ill = [
      for (final unit in orderForGoal(korean, 'my doctor').units) unit.id,
    ];
    expect(ill.take(4), ['ko1', 'ko2', 'ko12', 'ko15']);
  });

  test('a unit the learner has started stays ahead of a new order', () {
    final ids = [
      for (final unit in orderForGoal(
        curriculum,
        'travel',
        ['u14', 'u9', 'u8'],
        {'u2_l1', 'u6_l1'},
      ).units)
        unit.id,
    ];
    // u8 is wanted by the goal and the pick, so it follows the started one.
    expect(ids.take(6), [...basics, 'u6', 'u8']);
  });

  test('a trip needs prices and food right after finding the way', () {
    final korean = Curriculum.parse(
      File('assets/path/curriculum_ko.json').readAsStringSync(),
    );
    // What Gemma 4 E4B answered for a trip.
    final plan = [
      for (final number in [14, 15, 13, 7, 6, 8, 9, 10, 5, 4, 3, 11, 12])
        'ko$number',
    ];
    List<String> ids(String goal) => [
      for (final unit in orderForGoal(korean, goal, plan).units.skip(2))
        unit.id,
    ];
    expect(ids('Ich möchte zum Reisen lernen').take(7), [
      'ko14',
      'ko13',
      'ko15',
      'ko7',
      'ko3',
      'ko4',
      'ko6',
    ]);
    expect(ids(''), plan);
  });

  test('the model orders every unit, the goal only nudges', () {
    final later = [for (final unit in curriculum.units.skip(4)) unit.id];
    List<String>? parse(List<String> order) => PathPlanner.parse(
      'Sure: {"order":["${order.join('","')}"]}',
      curriculum,
    );
    List<String> ids(String goal, List<String> plan) => [
      for (final unit in orderForGoal(curriculum, goal, plan).units) unit.id,
    ];
    final reversed = later.reversed.toList();
    // Any two units can swap, such as the ninth and the tenth.
    expect(ids('', parse(reversed)!), [...basics, ...reversed]);
    // Made up, basic and repeated ids are dropped, missing ones follow.
    final some = parse(['u14', 'u9', 'u1', 'nonsense', 'u6', 'u9'])!;
    expect(some, ['u14', 'u9', 'u6']);
    expect(ids('', some).take(8), [...basics, 'u14', 'u9', 'u6', 'u5']);
    expect(ids('', some).toSet().length, curriculum.units.length);
    // A forgotten unit that the goal clearly needs still comes early.
    expect(ids('travel', some).skip(4).take(4), contains('u15'));
    // A copy of the list is no order.
    expect(parse(later), isNull);
    expect(PathPlanner.parse('no idea', curriculum), isNull);
  });

  test('the goal brings its units forward and the basics stay first', () {
    final written = [for (var i = 5; i <= 17; i++) 'u$i'];
    List<String> first(List<String> ids) => [
      ...basics,
      ...ids,
      ...written.where((id) => !ids.contains(id)),
    ];
    expect(
      order('travel to Japan'),
      first(['u8', 'u15', 'u16', 'u5', 'u6', 'u17', 'u11']),
    );
    expect(order('food'), first(['u6', 'u5']));
    expect(order('Ich will Anime verstehen'), first(['u7', 'u13', 'u10']));
    expect(order('my family'), first(['u9']));
    expect(order(''), first([]));
    expect(orderForGoal(curriculum, 'travel').units.map((u) => u.order), [
      for (var i = 1; i <= 17; i++) i,
    ]);
  });
}
