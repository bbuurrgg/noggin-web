part of 'project_canvas_view.dart';

class _CanvasPainter extends CustomPainter {
  const _CanvasPainter({
    required this.drawings,
    required this.activeStroke,
    required this.pendingStrokes,
    required this.activeColor,
  });

  final Iterable<BoardCanvasItem> drawings;
  final List<Offset> activeStroke;
  final List<_PendingCanvasStroke> pendingStrokes;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final drawing in drawings) {
      final colorValue = drawing.style['colorValue'];
      final strokeWidth = drawing.style['strokeWidth'];
      final points = _pointsFromMetadata(drawing.metadata['points']);
      _paintStroke(
        canvas,
        points,
        colorValue is int ? Color(colorValue) : Colors.black87,
        strokeWidth is num ? strokeWidth.toDouble() : 4,
      );
    }
    for (final stroke in pendingStrokes) {
      _paintStroke(canvas, stroke.points, stroke.color, stroke.strokeWidth);
    }
    _paintStroke(canvas, activeStroke, activeColor, 4);
  }

  void _paintStroke(
    Canvas canvas,
    List<Offset> points,
    Color color,
    double strokeWidth,
  ) {
    if (points.length < 2) {
      return;
    }

    final paint =
        Paint()
          ..color = color
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) {
    return oldDelegate.drawings != drawings ||
        oldDelegate.activeStroke != activeStroke ||
        oldDelegate.pendingStrokes != pendingStrokes ||
        oldDelegate.activeColor != activeColor;
  }
}

class _PendingCanvasStroke {
  const _PendingCanvasStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });

  final List<Offset> points;
  final Color color;
  final double strokeWidth;
}

List<Offset> _pointsFromMetadata(Object? value) {
  if (value is! List) {
    return const [];
  }

  return value
      .whereType<Map<dynamic, dynamic>>()
      .map((point) {
        final x = point['x'];
        final y = point['y'];
        if (x is num && y is num) {
          return Offset(x.toDouble(), y.toDouble());
        }
        return null;
      })
      .whereType<Offset>()
      .toList();
}

List<Offset> _simplifyStrokePoints(List<Offset> points) {
  if (points.length < 3) {
    return points;
  }

  const minDistance = 2.0;
  const tolerance = 1.25;
  final minDistanceSquared = minDistance * minDistance;
  final filtered = <Offset>[points.first];

  for (final point in points.skip(1)) {
    final previous = filtered.last;
    final dx = point.dx - previous.dx;
    final dy = point.dy - previous.dy;
    if (dx * dx + dy * dy >= minDistanceSquared) {
      filtered.add(point);
    }
  }

  if (filtered.last != points.last) {
    filtered.add(points.last);
  }
  if (filtered.length < 3) {
    return filtered;
  }

  return _simplifyStrokeRange(filtered, 0, filtered.length - 1, tolerance);
}

List<Offset> _simplifyStrokeRange(
  List<Offset> points,
  int start,
  int end,
  double tolerance,
) {
  var farthestIndex = start;
  var farthestDistance = 0.0;
  final toleranceSquared = tolerance * tolerance;

  for (var i = start + 1; i < end; i++) {
    final distance = _strokeDistanceToSegmentSquared(
      points[i],
      points[start],
      points[end],
    );
    if (distance > farthestDistance) {
      farthestDistance = distance;
      farthestIndex = i;
    }
  }

  if (farthestDistance <= toleranceSquared) {
    return [points[start], points[end]];
  }

  final first = _simplifyStrokeRange(points, start, farthestIndex, tolerance);
  final second = _simplifyStrokeRange(points, farthestIndex, end, tolerance);
  return [...first.take(first.length - 1), ...second];
}

double _strokeDistanceToSegmentSquared(Offset point, Offset start, Offset end) {
  final dx = end.dx - start.dx;
  final dy = end.dy - start.dy;
  final lengthSquared = dx * dx + dy * dy;
  if (lengthSquared == 0) {
    final pointDx = point.dx - start.dx;
    final pointDy = point.dy - start.dy;
    return pointDx * pointDx + pointDy * pointDy;
  }

  final t =
      (((point.dx - start.dx) * dx) + ((point.dy - start.dy) * dy)) /
      lengthSquared;
  final clampedT = t.clamp(0.0, 1.0);
  final closest = Offset(start.dx + clampedT * dx, start.dy + clampedT * dy);
  final closestDx = point.dx - closest.dx;
  final closestDy = point.dy - closest.dy;
  return closestDx * closestDx + closestDy * closestDy;
}
