import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:reaprime/src/tablet_ui/charts/chart_mesh.dart';
import 'package:reaprime/src/tablet_ui/charts/curve_samples.dart';
import 'package:reaprime/src/tablet_ui/dial_theme.dart';

const double _leftGutter = 28;
const double _rightGutter = 92;
const double _topInset = 10;
const double _timeAxisHeight = 24;
const double _cupHeight = 62;
const double _cupGap = 24;
const int _maxPoints = 160;
const int _bandSteps = 80;
const int _maxNamedEnds = 3;
const double _firstDropGrams = 0.5;

@immutable
class PastCurve {
  final CurveSamples samples;
  final double seconds;
  final String label;

  const PastCurve({
    required this.samples,
    required this.seconds,
    required this.label,
  });
}

sealed class ChartOverlay {
  const ChartOverlay();

  List<PastCurve> get curves;
}

class LastShotOverlay extends ChartOverlay {
  final PastCurve curve;

  const LastShotOverlay(this.curve);

  @override
  List<PastCurve> get curves => [curve];
}

class RecentShotsOverlay extends ChartOverlay {
  @override
  final List<PastCurve> curves;

  const RecentShotsOverlay(this.curves);
}

double curveEnd(CurveSamples samples) =>
    samples.isEmpty ? 0 : samples.seconds[samples.length - 1];

double? firstDropSeconds(CurveSamples samples) {
  for (var i = 0; i < samples.length; i++) {
    if (samples.weight[i] > _firstDropGrams) return samples.seconds[i];
  }
  return null;
}

double _valueAt(CurveSamples samples, Float32List values, double seconds) {
  if (samples.isEmpty || seconds > curveEnd(samples)) return double.nan;
  final near = samples.indexAt(seconds);
  return near == null ? values[0] : values[near];
}

@immutable
class StoryScale {
  final Size size;
  final double seconds;
  final double pressureMax;
  final double weightMax;
  final bool hasWeight;

  const StoryScale._({
    required this.size,
    required this.seconds,
    required this.pressureMax,
    required this.weightMax,
    required this.hasWeight,
  });

  factory StoryScale.of(
    Size size,
    CurveSamples samples,
    List<PastCurve> others,
  ) {
    final all = [samples, for (final other in others) other.samples];
    var seconds = 20.0;
    var peak = 0.0;
    var weight = 5.0;
    for (final curve in all) {
      seconds = math.max(seconds, curveEnd(curve));
      for (var i = 0; i < curve.length; i++) {
        peak = math.max(peak, math.max(curve.pressure[i], curve.flow[i]));
        if (curve.weight[i] > weight) weight = curve.weight[i];
      }
    }
    final step = _tickStep(seconds);
    return StoryScale._(
      size: size,
      seconds: (seconds / step).ceilToDouble() * step,
      pressureMax: peak <= 10 ? 10 : pressureFlowAxisMax,
      weightMax: weight * 1.1,
      hasWeight: samples.hasWeight,
    );
  }

  static double _tickStep(double seconds) =>
      math.max(1, (seconds / 60).ceil()) * 10;

  double get tickStep => _tickStep(seconds);

  double get plotBottom => size.height - _timeAxisHeight;

  double get mainBottom =>
      hasWeight ? plotBottom - _cupHeight - _cupGap : plotBottom;

  double get right => size.width - _rightGutter;

  double x(double seconds) =>
      _leftGutter + (right - _leftGutter) * seconds / this.seconds;

  double secondsAt(double x) =>
      ((x - _leftGutter) / (right - _leftGutter)).clamp(0.0, 1.0) * seconds;

  double pressureY(double value) =>
      mainBottom -
      (mainBottom - _topInset) * (value / pressureMax).clamp(0.0, 1.0);

  double weightY(double value) =>
      plotBottom - _cupHeight * (value / weightMax).clamp(0.0, 1.0);

  @override
  bool operator ==(Object other) =>
      other is StoryScale &&
      other.size == size &&
      other.seconds == seconds &&
      other.pressureMax == pressureMax &&
      other.weightMax == weightMax &&
      other.hasWeight == hasWeight;

  @override
  int get hashCode =>
      Object.hash(size, seconds, pressureMax, weightMax, hasWeight);
}

class ShotStoryChart extends StatefulWidget {
  final CurveSamples samples;
  final ChartOverlay? overlay;
  final Animation<double> reveal;
  final ValueNotifier<double?> moment;
  final String semanticsLabel;

  const ShotStoryChart({
    super.key,
    required this.samples,
    required this.reveal,
    required this.moment,
    required this.semanticsLabel,
    this.overlay,
  });

  @override
  State<ShotStoryChart> createState() => _ShotStoryChartState();
}

class _ShotStoryChartState extends State<ShotStoryChart> {
  _StoryScene? _scene;

  @override
  void dispose() {
    _scene?.dispose();
    super.dispose();
  }

  _StoryScene _sceneFor(Size size, DialTheme theme) {
    final current = _scene;
    if (current != null &&
        current.scale.size == size &&
        current.theme.finish == theme.finish &&
        current.length == widget.samples.length &&
        identical(current.samples, widget.samples) &&
        identical(current.overlay, widget.overlay)) {
      return current;
    }
    final next = _StoryScene(
      scale: StoryScale.of(
        size,
        widget.samples,
        widget.overlay?.curves ?? const [],
      ),
      samples: widget.samples,
      overlay: widget.overlay,
      theme: theme,
    );
    if (current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => current.dispose());
    }
    return _scene = next;
  }

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    return Semantics(
      label: widget.semanticsLabel,
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scene = _sceneFor(constraints.biggest, theme);
          void scrub(Offset position) => widget.moment.value = math.min(
            scene.scale.secondsAt(position.dx),
            curveEnd(widget.samples),
          );
          void release() => widget.moment.value = null;
          return GestureDetector(
            key: const Key('story-scrub'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (details) => scrub(details.localPosition),
            onHorizontalDragUpdate: (details) => scrub(details.localPosition),
            onHorizontalDragEnd: (_) => release(),
            onHorizontalDragCancel: release,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _StoryGridPainter(scene)),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    key: const Key('story-series'),
                    painter: _StorySeriesPainter(scene, widget.reveal),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _MomentPainter(scene, widget.moment),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

typedef _EndMark = ({Offset at, Color color, bool filled});
typedef _PlacedText = ({TextPainter text, Offset at});

class _StoryScene {
  final StoryScale scale;
  final CurveSamples samples;
  final ChartOverlay? overlay;
  final DialTheme theme;
  final int length;
  final List<_EndMark> ends = [];
  final List<_PlacedText> endLabels = [];
  final List<_PlacedText> axisLabels = [];
  late final double? firstDrop = scale.hasWeight
      ? firstDropSeconds(samples)
      : null;
  late final ui.Vertices? mesh = _buildMesh();

  _StoryScene({
    required this.scale,
    required this.samples,
    required this.overlay,
    required this.theme,
  }) : length = samples.length {
    _placeEnds();
    _placeAxis();
  }

  void dispose() {
    mesh?.dispose();
    for (final label in [...endLabels, ...axisLabels]) {
      label.text.dispose();
    }
  }

  List<double> get pressureTicks => [
    0,
    scale.pressureMax / 2,
    scale.pressureMax,
  ];

  List<Offset> _points(
    CurveSamples source,
    Float32List values,
    double Function(double) y,
  ) {
    final stride = math.max(1, (source.length / _maxPoints).ceil());
    return [
      for (var i = 0; i < source.length; i++)
        if ((i % stride == 0 || i == source.length - 1) && !values[i].isNaN)
          Offset(scale.x(source.seconds[i]), y(values[i])),
    ];
  }

  ui.Vertices? _buildMesh() {
    final builder = ChartMeshBuilder();
    final pressure = _points(samples, samples.pressure, scale.pressureY);
    final weight = scale.hasWeight
        ? _points(samples, samples.weight, scale.weightY)
        : const <Offset>[];
    builder
      ..area(
        pressure,
        baseline: scale.mainBottom,
        ceiling: _topInset,
        color: theme.seriesPressure,
      )
      ..area(
        weight,
        baseline: scale.plotBottom,
        ceiling: scale.plotBottom - _cupHeight,
        color: theme.seriesWeight,
      );
    switch (overlay) {
      case null:
        break;
      case LastShotOverlay(:final curve):
        final past = curve.samples;
        builder.dashes(
          _points(past, past.pressure, scale.pressureY),
          2.4,
          theme.foreground,
        );
        if (scale.hasWeight) {
          builder.dashes(
            _points(past, past.weight, scale.weightY),
            2.4,
            theme.foreground,
          );
        }
      case RecentShotsOverlay(:final curves):
        _addRange(builder, curves);
    }
    builder
      ..ribbon(
        _points(samples, samples.flow, scale.pressureY),
        3,
        theme.seriesFlow,
      )
      ..ribbon(pressure, 4.5, theme.seriesPressure)
      ..ribbon(weight, 3.5, theme.seriesWeight);
    return builder.build();
  }

  void _addRange(ChartMeshBuilder builder, List<PastCurve> curves) {
    final end = curves.fold(
      0.0,
      (longest, curve) => math.max(longest, curveEnd(curve.samples)),
    );
    final upper = <Offset>[];
    final lower = <Offset>[];
    for (var i = 0; i <= _bandSteps; i++) {
      final seconds = end * i / _bandSteps;
      final values = [
        for (final curve in curves)
          _valueAt(curve.samples, curve.samples.pressure, seconds),
      ].where((value) => !value.isNaN);
      if (values.isEmpty) continue;
      final x = scale.x(seconds);
      upper.add(Offset(x, scale.pressureY(values.reduce(math.max))));
      lower.add(Offset(x, scale.pressureY(values.reduce(math.min))));
    }
    final shade = theme.foreground.withValues(alpha: 0.18);
    builder.band(upper, lower, shade);
  }

  void _placeEnds() {
    if (samples.isEmpty) return;
    final last = samples.length - 1;
    final end = curveEnd(samples);
    void place(String name, double y, Color color) {
      final at = Offset(scale.x(end), y);
      ends.add((at: at, color: color, filled: true));
      final text = _text(name, theme.foreground, 14, FontWeight.w700);
      endLabels.add((text: text, at: at + Offset(12, -text.height / 2)));
    }

    var pressure = scale.pressureY(samples.pressure[last]);
    var flow = scale.pressureY(samples.flow[last]);
    if ((pressure - flow).abs() < 18) {
      final middle = (pressure + flow) / 2;
      final up = pressure <= flow ? -9.0 : 9.0;
      pressure = middle + up;
      flow = middle - up;
    }
    place('Pressure', pressure, theme.seriesPressure);
    place('Flow', flow, theme.seriesFlow);
    if (scale.hasWeight) {
      final weights = _points(samples, samples.weight, scale.weightY);
      place('In cup', weights.last.dy, theme.seriesWeight);
    }
    _placePastEnds();
  }

  void _placePastEnds() {
    final curves = overlay?.curves ?? const <PastCurve>[];
    var occupied = double.negativeInfinity;
    final ordered = [...curves]
      ..sort((a, b) => curveEnd(a.samples).compareTo(curveEnd(b.samples)));
    for (final curve in ordered) {
      final past = curve.samples;
      if (past.isEmpty) continue;
      final at = Offset(
        scale.x(curveEnd(past)),
        scale.pressureY(past.pressure[past.length - 1]),
      );
      ends.add((at: at, color: theme.foreground, filled: false));
      if (curves.length > _maxNamedEnds) continue;
      final text = _text(curve.label, theme.foreground, 13, FontWeight.w400);
      final left = at.dx - text.width / 2;
      if (left < occupied + 6) {
        text.dispose();
        continue;
      }
      occupied = left + text.width;
      endLabels.add((text: text, at: Offset(left, at.dy + 9)));
    }
  }

  void _placeAxis() {
    for (final value in pressureTicks) {
      final text = _text('${value.round()}', theme.muted, 13, FontWeight.w400);
      axisLabels.add((
        text: text,
        at: Offset(
          _leftGutter - 8 - text.width,
          scale.pressureY(value) - text.height / 2,
        ),
      ));
    }
    for (var t = 0.0; t <= scale.seconds; t += scale.tickStep) {
      final last = t + scale.tickStep > scale.seconds;
      final text = _text(
        last ? '${t.round()} s' : '${t.round()}',
        theme.muted,
        13,
        FontWeight.w400,
      );
      axisLabels.add((
        text: text,
        at: Offset(
          scale.x(t) - text.width / 2,
          scale.size.height - text.height,
        ),
      ));
    }
    final drop = firstDrop;
    if (drop == null) return;
    axisLabels.add((
      text: _text(
        'first drops, ${drop.round()} s',
        theme.muted,
        13,
        FontWeight.w400,
      ),
      at: Offset(scale.x(drop) + 7, _topInset + 2),
    ));
  }

  TextPainter _text(String text, Color color, double size, FontWeight weight) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontFamily: dialFontFamily,
            fontSize: size,
            height: 1.2,
            fontWeight: weight,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
}

class _StoryGridPainter extends CustomPainter {
  final _StoryScene scene;

  _StoryGridPainter(this.scene);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = scene.scale;
    final line = Paint()
      ..color = scene.theme.border
      ..strokeWidth = 1;
    void across(double y) =>
        canvas.drawLine(Offset(_leftGutter, y), Offset(scale.right, y), line);
    for (final value in scene.pressureTicks) {
      across(scale.pressureY(value));
    }
    if (scale.hasWeight) across(scale.plotBottom);
    final drop = scene.firstDrop;
    if (drop != null) {
      final x = scale.x(drop);
      canvas.drawLine(Offset(x, _topInset), Offset(x, scale.plotBottom), line);
    }
    for (final (:text, :at) in scene.axisLabels) {
      text.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_StoryGridPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene);
}

class _StorySeriesPainter extends CustomPainter {
  final _StoryScene scene;
  final Animation<double> reveal;

  _StorySeriesPainter(this.scene, this.reveal) : super(repaint: reveal);

  @override
  void paint(Canvas canvas, Size size) {
    final shown = reveal.value;
    final mesh = scene.mesh;
    if (mesh == null || shown <= 0) return;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(0, 0, size.width * shown, size.height),
      doAntiAlias: false,
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    canvas.restore();
    if (shown < 1) return;
    final rim = scene.theme.backdrop.last;
    for (final (:at, :color, :filled) in scene.ends) {
      canvas.drawCircle(
        at,
        filled ? 7 : 6,
        Paint()..color = filled ? rim : color,
      );
      canvas.drawCircle(
        at,
        filled ? 5 : 4,
        Paint()..color = filled ? color : rim,
      );
    }
    for (final (:text, :at) in scene.endLabels) {
      text.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_StorySeriesPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene) ||
      !identical(oldDelegate.reveal, reveal);
}

class _MomentPainter extends CustomPainter {
  final _StoryScene scene;
  final ValueNotifier<double?> moment;

  _MomentPainter(this.scene, this.moment) : super(repaint: moment);

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = moment.value;
    if (seconds == null) return;
    final x = scene.scale.x(seconds);
    canvas.drawLine(
      Offset(x, _topInset),
      Offset(x, scene.scale.plotBottom),
      Paint()
        ..color = scene.theme.foreground
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_MomentPainter oldDelegate) =>
      !identical(oldDelegate.scene, scene);
}
