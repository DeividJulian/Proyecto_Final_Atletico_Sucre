import 'package:flutter/material.dart';

import 'tokens.dart';

/// Width classes of the window (dp).
enum WindowSize {
  /// 320–359: Android Go and low-end phones
  small,

  /// 360–411: most phones
  normal,

  /// 412–599: large phones
  large,

  /// 600–839: tablets and foldables → navigation rail
  medium,

  /// 840 or more: big tablets → two columns
  expanded;

  static WindowSize fromWidth(double width) {
    if (width < Breakpoints.small) return WindowSize.small;
    if (width < Breakpoints.large) return WindowSize.normal;
    if (width < Breakpoints.medium) return WindowSize.large;
    if (width < Breakpoints.expanded) return WindowSize.medium;
    return WindowSize.expanded;
  }

  static WindowSize of(BuildContext context) => fromWidth(MediaQuery.sizeOf(context).width);

  bool get isPhone => index <= WindowSize.large.index;
  bool get usesRail => index >= WindowSize.medium.index;
  bool get isExpanded => this == WindowSize.expanded;

  /// Side margin of the pages.
  double get gutter => switch (this) {
        WindowSize.small => AppSpace.md,
        WindowSize.normal || WindowSize.large => AppSpace.lg,
        WindowSize.medium => AppSpace.xl,
        WindowSize.expanded => AppSpace.xxl,
      };

  /// Columns of card lists (children, notices…).
  int get columns => switch (this) {
        WindowSize.medium => 2,
        WindowSize.expanded => 2,
        _ => 1,
      };
}

/// Scrollable page: responsive side margins, centred readable width, and room for the system bars
/// (edge-to-edge on Android 15: the content must not go under the gesture/navigation bar).
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.maxWidth = AppSizes.contentWidth, this.controller});

  final List<Widget> children;
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final size = WindowSize.of(context);
    final insets = MediaQuery.paddingOf(context);
    return ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        size.gutter + insets.left,
        size.gutter,
        size.gutter + insets.right,
        size.gutter + insets.bottom + AppSpace.lg,
      ),
      children: [
        for (final child in children)
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              // Full width of the column: short texts stay left aligned and cards stretch
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
      ],
    );
  }
}

/// Cards in 1 column on phones and 2 on tablets, with the same spacing everywhere.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.spacing = AppSpace.md});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final columns = WindowSize.of(context).columns;
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final child in children) SizedBox(width: width, child: child)],
        );
      },
    );
  }
}
