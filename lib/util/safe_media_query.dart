import 'package:flutter/widgets.dart';

/// Returns [data] with every geometric value made finite.
///
/// Android can report `NaN` screen insets during the first warm-up frame.
/// Those values reach `SafeArea`, which then deflates the layout constraints to
/// `NaN` and made the shell build a `SizedBox` with a `NaN` height. Replacing
/// them with zero keeps the first frame harmless; the next real frame supplies
/// the actual metrics.
MediaQueryData sanitizeMediaQuery(MediaQueryData data) {
  final size = data.size;
  final devicePixelRatio = data.devicePixelRatio;
  return data.copyWith(
    size:
        size.width.isFinite &&
            size.height.isFinite &&
            size.width > 0 &&
            size.height > 0
        ? size
        : const Size(402, 800),
    devicePixelRatio: devicePixelRatio.isFinite && devicePixelRatio > 0
        ? devicePixelRatio
        : 1,
    padding: _finiteInsets(data.padding),
    viewPadding: _finiteInsets(data.viewPadding),
    viewInsets: _finiteInsets(data.viewInsets),
    systemGestureInsets: _finiteInsets(data.systemGestureInsets),
  );
}

EdgeInsets _finiteInsets(EdgeInsets value) {
  double safe(double v) => v.isFinite && v >= 0 ? v : 0;
  return EdgeInsets.fromLTRB(
    safe(value.left),
    safe(value.top),
    safe(value.right),
    safe(value.bottom),
  );
}
