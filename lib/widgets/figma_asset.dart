import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

class FigmaAsset extends StatelessWidget {
  const FigmaAsset(
    this.path, {
    required this.width,
    required this.height,
    this.fit = BoxFit.contain,
    this.color,
    super.key,
  });

  final String path;
  final double width;
  final double height;
  final BoxFit fit;

  /// Optional tint for single-colour assets. Multi-colour artwork should leave
  /// this null so its own colours are preserved.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color;
    if (path.toLowerCase().endsWith('.svg')) {
      return SvgPicture.asset(
        path,
        width: width,
        height: height,
        fit: fit,
        colorFilter: tint == null
            ? null
            : ColorFilter.mode(tint, BlendMode.srcIn),
      );
    }
    return Image.asset(
      path,
      width: width,
      height: height,
      fit: fit,
      color: tint,
      colorBlendMode: tint == null ? null : BlendMode.srcIn,
    );
  }
}
