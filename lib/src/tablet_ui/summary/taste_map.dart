import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reaprime/src/controllers/shot_editor.dart';
import 'package:reaprime/src/controllers/shot_review_session.dart';
import 'package:reaprime/src/models/data/taste_point.dart';
import 'package:reaprime/src/tablet_ui/dial_theme.dart';
import 'package:reaprime/src/tablet_ui/panels/shot_review.dart'
    show formatRating;

typedef PastTaste = ({TastePoint taste, double? rating});

const double _inset = 30;
const double _markerRadius = 22;
const double _pastRadius = 13;
const double _labelReach = 0.75;
const double _labelWidth = 104;
const double _labelHeight = 48;

class TastePanel extends StatelessWidget {
  final ShotReviewSession session;
  final List<PastTaste> past;

  const TastePanel({super.key, required this.session, this.past = const []});

  void _place(TastePoint point, {required bool onMarker}) => session.edit(
    onMarker ? const ShotEdit(clearTaste: true) : ShotEdit(taste: point),
  );

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final taste = session.taste;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 30,
              child: Text(
                'How did it taste?',
                style: TextStyle(
                  color: theme.foreground,
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TasteMap(
                taste: taste,
                rating: session.enjoyment,
                past: past,
                onPlace: session.acceptsEdits ? _place : null,
              ),
            ),
            SizedBox(
              height: 42,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  taste == null
                      ? 'Closer to an edge means more of it.'
                      : 'Logged: ${taste.description}. ${taste.advice}',
                  key: const Key('taste-status'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: taste == null ? theme.muted : theme.foreground,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class TasteMap extends StatelessWidget {
  final TastePoint? taste;
  final double? rating;
  final List<PastTaste> past;
  final void Function(TastePoint point, {required bool onMarker})? onPlace;

  const TasteMap({
    super.key,
    required this.taste,
    required this.rating,
    required this.past,
    required this.onPlace,
  });

  static Offset _offsetOf(TastePoint point, Size size) => Offset(
    size.width / 2 + point.balance * (size.width / 2 - _inset),
    size.height / 2 - point.strength * (size.height / 2 - _inset),
  );

  static TastePoint _pointAt(Offset offset, Size size) => TastePoint(
    balance: (offset.dx - size.width / 2) / (size.width / 2 - _inset),
    strength: (size.height / 2 - offset.dy) / (size.height / 2 - _inset),
  );

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    final onPlace = this.onPlace;
    final taste = this.taste;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        void tap(TapUpDetails details) {
          final marker = taste == null ? null : _offsetOf(taste, size);
          onPlace!(
            _pointAt(details.localPosition, size),
            onMarker:
                marker != null &&
                (marker - details.localPosition).distance <= _markerRadius,
          );
        }

        return GestureDetector(
          key: const Key('taste-map'),
          behavior: HitTestBehavior.opaque,
          onTapUp: onPlace == null ? null : tap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  painter: _TasteSurfacePainter(
                    theme: theme,
                    past: taste == null ? const [] : past,
                  ),
                ),
              ),
              if (taste == null) _buildPrompt(theme),
              for (final (label, alignment, balance, strength) in const [
                ('Strong', Alignment.topCenter, 0.0, _labelReach),
                ('Watery', Alignment.bottomCenter, 0.0, -_labelReach),
                ('Sour', Alignment.centerLeft, -_labelReach, 0.0),
                ('Bitter', Alignment.centerRight, _labelReach, 0.0),
              ])
                _buildLabel(
                  label,
                  alignment,
                  TastePoint(balance: balance, strength: strength),
                ),
              if (taste != null)
                Positioned.fromRect(
                  rect: Rect.fromCircle(
                    center: _offsetOf(taste, size),
                    radius: _markerRadius,
                  ),
                  child: IgnorePointer(child: _buildMarker(theme)),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPrompt(DialTheme theme) => Center(
    child: Column(
      key: const Key('taste-prompt'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Tap anywhere',
          style: TextStyle(
            color: theme.foreground,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          'middle = just right',
          style: TextStyle(color: theme.muted, fontSize: 15),
        ),
      ],
    ),
  );

  Widget _buildLabel(String label, Alignment alignment, TastePoint point) =>
      Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _TasteLabel(
            label: label,
            onTap: onPlace == null
                ? null
                : () => onPlace!(point, onMarker: taste == point),
          ),
        ),
      );

  Widget _buildMarker(DialTheme theme) {
    final rating = this.rating;
    return DecoratedBox(
      key: const Key('taste-marker'),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.foreground,
        border: Border.all(color: theme.backdrop.last, width: 3),
      ),
      child: Center(
        child: rating == null
            ? Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.backdrop.last,
                ),
              )
            : Text(
                formatRating(rating),
                style: TextStyle(
                  color: theme.backdrop.last,
                  fontSize: 17,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class _TasteLabel extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _TasteLabel({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: theme.soft,
        shape: StadiumBorder(side: BorderSide(color: theme.border)),
        child: InkWell(
          key: Key('taste-${label.toLowerCase()}'),
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            width: _labelWidth,
            height: _labelHeight,
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: theme.foreground,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TasteSurfacePainter extends CustomPainter {
  final DialTheme theme;
  final List<PastTaste> past;

  _TasteSurfacePainter({required this.theme, required this.past});

  @override
  void paint(Canvas canvas, Size size) {
    final surface = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      const Radius.circular(24),
    );
    canvas.drawRRect(surface, Paint()..color = theme.soft);
    canvas.drawRRect(
      surface,
      Paint()
        ..color = theme.border
        ..style = PaintingStyle.stroke,
    );
    final glow = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) * 0.36,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            theme.active.withValues(alpha: 0.28),
            theme.active.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    for (final (:taste, :rating) in past) {
      _paintPast(canvas, TasteMap._offsetOf(taste, size), rating);
    }
  }

  void _paintPast(Canvas canvas, Offset center, double? rating) {
    canvas.drawCircle(
      center,
      _pastRadius,
      Paint()..color = theme.accent.withValues(alpha: 0.2),
    );
    canvas.drawCircle(
      center,
      _pastRadius,
      Paint()
        ..color = theme.accent.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke,
    );
    if (rating == null) return;
    final text = TextPainter(
      text: TextSpan(
        text: formatRating(rating),
        style: TextStyle(
          color: theme.muted,
          fontFamily: dialFontFamily,
          fontSize: 13,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_TasteSurfacePainter oldDelegate) =>
      oldDelegate.theme.finish != theme.finish ||
      !identical(oldDelegate.past, past);
}
