import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 24 bars, one per hour of the day. Late-night hours (22:00 to 03:59) use [hot].
class HourChart extends StatelessWidget {
  const HourChart({
    super.key,
    required this.hours,
    required this.ink,
    required this.hot,
    required this.labelColor,
    this.height = 64,
  });

  final List<int> hours;
  final Color ink, hot, labelColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final peak = hours.reduce((a, b) => a > b ? a : b);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var h = 0; h < 24; h++) ...[
                if (h > 0) const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    height: 4 + (height - 4) * (hours[h] / peak),
                    decoration: BoxDecoration(
                      color: (h >= 22 || h <= 3) ? hot : ink,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final t in ['00', '06', '12', '18', '23'])
              Text(t, style: T.mono(10, color: labelColor)),
          ],
        ),
      ],
    );
  }
}
