import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// Task 1 spike: does fl_chart render and build on both target platforms?
///
/// Uses real-shaped data rather than a smooth demo curve. This child
/// practises in bursts — 2 Jul, 6 Jul, 3 Aug, 23-24 Aug — so most days are
/// zero, and the question worth answering is whether a sparse series reads at
/// all. A library that looks good on evenly spaced sample data and unreadable
/// on real gaps would pass a naive spike and fail in the app.
///
///   flutter run -d macos -t tool/chart_spike.dart
///   flutter build apk --debug -t tool/chart_spike.dart   (then adb logcat)
void main() => runApp(const _SpikeApp());

/// Minutes practised per day across a fortnight, with the gaps real data has.
const _minutesPerDay = <double>[
  0, 0, 0, 12, 0, 0, 0, 0, 0, 0, 0, 4, 9, 0,
];

/// Accuracy per attempt, as a fraction. Sparse and jumpy, like the real thing.
const _accuracy = <FlSpot>[
  FlSpot(3, 0.66),
  FlSpot(11, 1.0),
  FlSpot(12, 0.75),
];

class _SpikeApp extends StatelessWidget {
  const _SpikeApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'chart spike',
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(
          appBar: AppBar(title: const Text('Chart spike')),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Minutes per day (sparse, as real data is)'),
                const SizedBox(height: 8),
                SizedBox(height: 140, child: BarChart(_bars())),
                const SizedBox(height: 24),
                const Text('Accuracy per attempt'),
                const SizedBox(height: 8),
                SizedBox(height: 140, child: LineChart(_line())),
                const SizedBox(height: 16),
                const Text('SPIKE|OK if both charts are visible above'),
              ],
            ),
          ),
        ),
      );

  BarChartData _bars() => BarChartData(
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(
          leftTitles: AxisTitles(),
          topTitles: AxisTitles(),
          rightTitles: AxisTitles(),
        ),
        barGroups: [
          for (var i = 0; i < _minutesPerDay.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(toY: _minutesPerDay[i], width: 10),
            ]),
        ],
      );

  LineChartData _line() => LineChartData(
        minY: 0,
        maxY: 1,
        borderData: FlBorderData(show: false),
        titlesData: const FlTitlesData(
          topTitles: AxisTitles(),
          rightTitles: AxisTitles(),
        ),
        lineBarsData: [
          LineChartBarData(spots: _accuracy, isCurved: false, barWidth: 3),
        ],
      );
}
