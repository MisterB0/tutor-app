import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/util/safe_media_query.dart';

void main() {
  test('replaces non-finite metrics with safe values', () {
    final data = MediaQueryData(
      size: const Size(double.nan, 800),
      devicePixelRatio: double.nan,
      padding: const EdgeInsets.fromLTRB(double.nan, 24, 0, double.nan),
      viewPadding: const EdgeInsets.only(bottom: double.nan),
      viewInsets: const EdgeInsets.only(bottom: double.nan),
      systemGestureInsets: const EdgeInsets.only(left: double.nan),
    );

    final safe = sanitizeMediaQuery(data);

    expect(safe.size, const Size(402, 800));
    expect(safe.devicePixelRatio, 1);
    expect(safe.padding, const EdgeInsets.fromLTRB(0, 24, 0, 0));
    expect(safe.viewPadding, EdgeInsets.zero);
    expect(safe.viewInsets, EdgeInsets.zero);
    expect(safe.systemGestureInsets, EdgeInsets.zero);
  });

  test('keeps valid metrics untouched', () {
    const data = MediaQueryData(
      size: Size(1080, 2400),
      devicePixelRatio: 2.6,
      padding: EdgeInsets.only(top: 63),
    );

    expect(sanitizeMediaQuery(data), data);
  });
}
