import 'package:core/core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:friend_user/l10n/tr.dart';

typedef TrendPoint = ({DateTime day, double value});

/// One measure over time. Points sit on their real dates, so a week without
/// an entry looks like a week. Touch a point for its value and date.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.min,
    required this.max,
    required this.interval,
    required this.describe,
    this.from,
    this.to,
    this.axisLabel,
    this.height = 220,
  });

  final List<TrendPoint> points;
  final double min, max, interval;

  /// Words for a value, shown when its point is touched.
  final String Function(double value) describe;
  final DateTime? from, to;
  final String Function(double value)? axisLabel;
  final double height;

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: FriendColors.textSecondary);
    final start = _day(from ?? points.first.day);
    final end = _day(to ?? points.last.day);
    final span = end.difference(start).inDays.clamp(1, 100000).toDouble();
    final step = (span / 4).ceilToDouble();
    final spots = [
      for (final p in points) FlSpot(_day(p.day).difference(start).inDays.toDouble(), p.value.clamp(min, max)),
    ];
    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: span,
          minY: min,
          maxY: max,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              barWidth: 2,
              color: FriendColors.primary,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (_, _, _, _) =>
                    FlDotCirclePainter(radius: 4, color: FriendColors.primary, strokeWidth: 2, strokeColor: FriendColors.surface),
              ),
              belowBarData: BarAreaData(show: true, color: FriendColors.primary.withValues(alpha: 0.08)),
            ),
          ],
          lineTouchData: LineTouchData(
            touchSpotThreshold: 24,
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => FriendColors.ink,
              getTooltipItems: (touched) => [
                for (final s in touched)
                  LineTooltipItem(
                    '${describe(points[s.spotIndex].value)}\n${trDate('d MMM yyyy', points[s.spotIndex].day)}',
                    const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                  ),
              ],
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: interval,
                reservedSize: axisLabel == null ? 28 : 72,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(axisLabel?.call(v) ?? v.toInt().toString(), style: style),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: step,
                maxIncluded: false,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(trDate('d MMM', DateTime(start.year, start.month, start.day + v.round())), style: style),
                ),
              ),
            ),
            rightTitles: const AxisTitles(),
            topTitles: const AxisTitles(),
          ),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (_) => const FlLine(color: FriendColors.divider, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
        ),
      ),
    );
  }
}
