import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:reaprime/src/tablet_ui/charts/curve_samples.dart';
import 'package:reaprime/src/tablet_ui/charts/shot_story_chart.dart';
import 'package:reaprime/src/tablet_ui/dial_theme.dart';
import 'package:reaprime/src/tablet_ui/dial_widgets.dart';
import 'package:reaprime/src/tablet_ui/summary/recent_shots.dart';
import 'package:reaprime/src/tablet_ui/summary/segmented_pills.dart';

enum ChartComparison { none, last, recent }

const Duration chartRevealDuration = Duration(milliseconds: 750);

class ShotChartPage extends StatefulWidget {
  final CurveSamples samples;
  final double seconds;
  final double? yieldGrams;
  final RecentShots recent;
  final bool visible;

  const ShotChartPage({
    super.key,
    required this.samples,
    required this.seconds,
    required this.yieldGrams,
    required this.recent,
    required this.visible,
  });

  @override
  State<ShotChartPage> createState() => _ShotChartPageState();
}

class _ShotChartPageState extends State<ShotChartPage>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double?> _moment = ValueNotifier(null);
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: chartRevealDuration,
  );
  late final CurvedAnimation _eased = CurvedAnimation(
    parent: _reveal,
    curve: Curves.easeOutCubic,
  );
  ChartComparison _comparison = ChartComparison.none;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _reveal.forward();
  }

  @override
  void didUpdateWidget(ShotChartPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) _reveal.forward(from: 0);
  }

  @override
  void dispose() {
    _eased.dispose();
    _reveal.dispose();
    _moment.dispose();
    super.dispose();
  }

  void _compare(ChartComparison comparison) {
    if (comparison == _comparison) return;
    setState(() => _comparison = comparison);
    _reveal.forward(from: 0);
  }

  ChartOverlay? get _overlay => switch (_comparison) {
    ChartComparison.none => null,
    ChartComparison.last => widget.recent.last,
    ChartComparison.recent => widget.recent.recent,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.recent,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<double?>(
                  valueListenable: _moment,
                  builder: (context, moment, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: moment == null
                          ? _totals()
                          : _momentFigures(moment),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              if (widget.recent.last != null)
                SegmentedPills<ChartComparison>(
                  selected: _comparison,
                  onSelected: _compare,
                  options: [
                    (ChartComparison.none, 'This shot', 'chart-only-this'),
                    (
                      ChartComparison.last,
                      'vs ${widget.recent.lastName}',
                      'chart-vs-last',
                    ),
                    if (widget.recent.recent != null)
                      (ChartComparison.recent, 'vs 10 days', 'chart-vs-recent'),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ShotStoryChart(
            key: const Key('summary-chart'),
            samples: widget.samples,
            overlay: _overlay,
            reveal: _eased,
            moment: _moment,
            semanticsLabel:
                'Shot chart, ${widget.seconds.toStringAsFixed(1)} seconds long',
          ),
        ),
      ],
    ),
  );

  List<Widget> _totals() {
    final yielded = widget.yieldGrams;
    return [
      _Figure(
        id: 'time',
        value: widget.seconds.round().toString(),
        unit: 'seconds',
        label: 'Shot time',
      ),
      if (yielded != null)
        _Figure(
          id: 'yield',
          value: yielded.toStringAsFixed(1),
          unit: 'g',
          label: 'In your cup',
        ),
      ?_comparisonFigure(),
    ];
  }

  Widget? _comparisonFigure() {
    switch (_overlay) {
      case null:
        return null;
      case LastShotOverlay(:final curve):
        final difference = (widget.seconds - curve.seconds).round();
        final than = widget.recent.lastName == 'yesterday'
            ? 'yesterday'
            : 'your last shot';
        return _Figure(
          id: 'comparison',
          value: difference == 0 ? 'Same' : '${difference.abs()}',
          unit: difference == 0 ? 'time' : 'seconds',
          label: switch (difference) {
            0 => 'As $than',
            > 0 => 'Longer than $than',
            _ => 'Shorter than $than',
          },
        );
      case RecentShotsOverlay(:final curves):
        final times = [for (final curve in curves) curve.seconds.round()];
        final low = times.reduce(math.min);
        final high = times.reduce(math.max);
        return _Figure(
          id: 'comparison',
          value: low == high ? '$low' : '$low to $high',
          unit: 'seconds',
          label: 'Your other ${curves.length} shots, last 10 days',
        );
    }
  }

  List<Widget> _momentFigures(double moment) {
    final samples = widget.samples;
    final theme = DialThemeScope.of(context);
    final index = samples.indexAt(moment);
    if (index == null) return const [];
    Widget figure(
      String id,
      Float32List values,
      String unit,
      String label,
      Color? color,
    ) => _Figure(
      id: id,
      value: values[index].isNaN ? '-' : values[index].toStringAsFixed(1),
      unit: unit,
      label: label,
      color: color,
    );
    return [
      _Figure(
        id: 'moment',
        value: moment.toStringAsFixed(1),
        unit: 's',
        label: 'Time',
      ),
      figure(
        'pressure',
        samples.pressure,
        'bar',
        'Pressure',
        theme.seriesPressure,
      ),
      figure('flow', samples.flow, 'ml/s', 'Flow', theme.seriesFlow),
      if (samples.hasWeight)
        figure('weight', samples.weight, 'g', 'In cup', theme.seriesWeight),
      figure('temperature', samples.temperature, '°C', 'Water', null),
    ];
  }
}

class _Figure extends StatelessWidget {
  final String id;
  final String value;
  final String unit;
  final String label;
  final Color? color;

  const _Figure({
    required this.id,
    required this.value,
    required this.unit,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    final color = this.color;
    return Padding(
      padding: const EdgeInsets.only(right: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            key: Key('chart-$id'),
            TextSpan(
              text: value,
              children: [
                TextSpan(
                  text: ' $unit',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            style: TextStyle(
              color: theme.foreground,
              fontSize: 30,
              height: 1.1,
              letterSpacing: -0.8,
              fontWeight: FontWeight.w700,
              fontFeatures: tabularFigures,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color != null) ...[
                Container(width: 13, height: 4, color: color),
                const SizedBox(width: 6),
              ],
              Text(label, style: TextStyle(color: theme.muted, fontSize: 14)),
            ],
          ),
        ],
      ),
    );
  }
}
