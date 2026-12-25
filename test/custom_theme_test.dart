// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/theme/app_theme.dart';

void main() {
  test('custom colours survive saving and stay readable', () {
    const colors = CustomColors(
      background: Color(0xFF000000),
      primary: Color(0xFF00FF00),
      secondary: Color(0xFF202020),
      text: Color(0xFF050505),
    );
    final restored = CustomColors.decode(colors.encode());
    expect(restored.values, colors.values);
    expect(restored.palette.ink, Colors.white);
    expect(CustomColors.decode('broken').values, CustomColors.initial.values);
  });
}
