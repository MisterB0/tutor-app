// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../util/shell_metrics.dart';

/// The menu beside the page on wide screens: a Material 3 drawer that stays
/// open and morphs away when closed.
class SidePanel extends StatelessWidget {
  const SidePanel({
    required this.open,
    required this.height,
    required this.menu,
    required this.settingsButton,
    super.key,
  });

  final bool open;
  final double height;

  /// The menu page, which needs [minHeight] for all its entries.
  final Widget menu;

  /// Fills the panel and places itself at its bottom.
  final Widget settingsButton;

  static const double minHeight = 600;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubicEmphasized,
      width: open ? ShellMetrics.panelWidth : 0,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(open ? 28 : 64),
        ),
      ),
      // Laid out at full width, so the content slides instead of squeezing.
      child: OverflowBox(
        alignment: Alignment.centerRight,
        minWidth: ShellMetrics.panelWidth,
        maxWidth: ShellMetrics.panelWidth,
        child: ExcludeSemantics(
          excluding: !open,
          child: Stack(
            children: [
              // Scrolls where a phone held sideways is too short.
              Positioned.fill(
                bottom: 80,
                child: SingleChildScrollView(
                  child: SizedBox(
                    height: height > minHeight ? height - 80 : minHeight,
                    child: menu,
                  ),
                ),
              ),
              Positioned.fill(child: settingsButton),
            ],
          ),
        ),
      ),
    );
  }
}
