import 'package:flutter/material.dart';

import '../core/theme.dart';

/// From this width the app uses a side navigation instead of the bottom bar.
const kSideNavWidth = 760.0;

/// From this content width a page can show two columns.
const kTwoColumns = 1000.0;

/// How wide a tab's content grows on a big screen before it stops (the rest stays empty).
const kPageMax = 1400.0;

/// Below this width [TwoColumns] stacks its sides.
const kStackBelow = 860.0;

bool isWideScreen(BuildContext context) => MediaQuery.sizeOf(context).width >= kSideNavWidth;

/// Keeps reading content at a comfortable width on big screens, centred. On a phone it does nothing.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// A full page pushed on top (battle, chat, privacy): centred on big screens, on the app's ground.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: C.bg,
    child: ContentWidth(maxWidth: 820, child: child),
  );
}

/// A part of a [SplitPage]: in one column on a phone, in the right column on a wide screen when [right].
class SplitSection {
  const SplitSection(this.children, {this.right = false});
  final List<Widget> children;
  final bool right;
}

/// One scrolling page. On a phone the sections stack in the order given; on a wide screen the
/// [top] spans the width and the sections split into a main column and a side column.
class SplitPage extends StatelessWidget {
  const SplitPage({super.key, required this.top, required this.sections});
  final List<Widget> top;
  final List<SplitSection> sections;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < kTwoColumns) {
          return ContentWidth(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [...top, for (final s in sections) ...s.children],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 48),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kPageMax),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...top,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final s in sections)
                              if (!s.right) ...s.children,
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final s in sections)
                              if (s.right) ...s.children,
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Cards in one column on a phone, two side by side when there is room.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.children, this.minCardWidth = 400});
  final List<Widget> children;
  final double minCardWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = (c.maxWidth / minCardWidth).floor().clamp(1, 3);
        if (cols == 1) return Column(children: children);
        return Column(
          children: [
            for (var i = 0; i < children.length; i += cols)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var j = 0; j < cols; j++)
                    Expanded(child: i + j < children.length ? children[i + j] : const SizedBox.shrink()),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Two sides next to each other on a wide screen, one under the other on a phone.
/// [gap] is the space between them.
class TwoColumns extends StatelessWidget {
  const TwoColumns({
    super.key,
    required this.left,
    required this.right,
    this.gap = 28,
    this.leftFlex = 1,
    this.rightFlex = 1,
    this.rightFirstWhenStacked = false,
  });
  final List<Widget> left, right;
  final double gap;
  final int leftFlex, rightFlex;

  /// On a phone the right side comes first (the small, urgent things above the main list).
  final bool rightFirstWhenStacked;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < kStackBelow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rightFirstWhenStacked ? [...right, ...left] : [...left, ...right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: leftFlex,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left),
            ),
            SizedBox(width: gap),
            Expanded(
              flex: rightFlex,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right),
            ),
          ],
        );
      },
    );
  }
}

/// Tiles in as many columns as fit at [minTileWidth], with [gap] between them.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.minTileWidth = 250, this.gap = 10, this.maxColumns = 6});
  final List<Widget> children;
  final double minTileWidth, gap;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = ((c.maxWidth + gap) / (minTileWidth + gap)).floor().clamp(1, maxColumns);
        return Column(
          children: [
            for (var i = 0; i < children.length; i += cols) ...[
              if (i > 0) SizedBox(height: gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var j = 0; j < cols; j++) ...[
                    if (j > 0) SizedBox(width: gap),
                    Expanded(child: i + j < children.length ? children[i + j] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
