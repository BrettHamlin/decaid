import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

const double _feather = 0.7;
const double _areaPeakAlpha = 0.45;
const double _areaFloorAlpha = 0.03;

class ChartMeshBuilder {
  final List<double> _positions = [];
  final List<int> _colors = [];
  final List<int> _indices = [];

  int get _next => _positions.length ~/ 2;

  void _vertex(double x, double y, int color) {
    _positions
      ..add(x)
      ..add(y);
    _colors.add(color);
  }

  void _quads(int first, int columns, int rows) {
    for (var row = 0; row < rows - 1; row++) {
      for (var column = 0; column < columns - 1; column++) {
        final a = first + row * columns + column;
        _indices.addAll([
          a,
          a + 1,
          a + columns,
          a + 1,
          a + columns + 1,
          a + columns,
        ]);
      }
    }
  }

  void ribbon(List<ui.Offset> points, double width, ui.Color color) {
    if (points.length < 2) return;
    final first = _next;
    final solid = color.toARGB32();
    final clear = color.withValues(alpha: 0).toARGB32();
    final inner = math.max(0.0, width / 2 - _feather);
    final outer = width / 2 + _feather;
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final along =
          points[math.min(points.length - 1, i + 1)] -
          points[math.max(0, i - 1)];
      final length = along.distance;
      final normal = length == 0
          ? const ui.Offset(0, 1)
          : ui.Offset(-along.dy / length, along.dx / length);
      for (final (offset, shade) in [
        (outer, clear),
        (inner, solid),
        (-inner, solid),
        (-outer, clear),
      ]) {
        _vertex(
          point.dx + normal.dx * offset,
          point.dy + normal.dy * offset,
          shade,
        );
      }
    }
    _quads(first, 4, points.length);
  }

  void dashes(
    List<ui.Offset> points,
    double width,
    ui.Color color, {
    double on = 5,
    double off = 5,
  }) {
    var run = <ui.Offset>[];
    var travelled = 0.0;
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1];
      final step = points[i] - from;
      final length = step.distance;
      var at = 0.0;
      while (at < length) {
        final phase = travelled % (on + off);
        final drawing = phase < on;
        final advance = math.max(
          0.01,
          math.min((drawing ? on : on + off) - phase, length - at),
        );
        if (drawing) {
          if (run.isEmpty) run.add(from + step * (at / length));
          run.add(from + step * math.min(1, (at + advance) / length));
        } else if (run.isNotEmpty) {
          ribbon(run, width, color);
          run = [];
        }
        at += advance;
        travelled += advance;
      }
    }
    ribbon(run, width, color);
  }

  void area(
    List<ui.Offset> points, {
    required double baseline,
    required double ceiling,
    required ui.Color color,
  }) {
    if (points.length < 2) return;
    final first = _next;
    final floor = color.withValues(alpha: _areaFloorAlpha).toARGB32();
    for (final point in points) {
      final height = ((baseline - point.dy) / (baseline - ceiling)).clamp(
        0.0,
        1.0,
      );
      final alpha =
          _areaFloorAlpha + (_areaPeakAlpha - _areaFloorAlpha) * height;
      _vertex(point.dx, point.dy, color.withValues(alpha: alpha).toARGB32());
      _vertex(point.dx, baseline, floor);
    }
    _quads(first, 2, points.length);
  }

  void band(List<ui.Offset> upper, List<ui.Offset> lower, ui.Color color) {
    if (upper.length < 2) return;
    final first = _next;
    for (var i = 0; i < upper.length; i++) {
      _vertex(upper[i].dx, upper[i].dy, color.toARGB32());
      _vertex(lower[i].dx, lower[i].dy, color.toARGB32());
    }
    _quads(first, 2, upper.length);
  }

  ui.Vertices? build() => _indices.isEmpty
      ? null
      : ui.Vertices.raw(
          ui.VertexMode.triangles,
          Float32List.fromList(_positions),
          colors: Int32List.fromList(_colors),
          indices: Uint16List.fromList(_indices),
        );
}
