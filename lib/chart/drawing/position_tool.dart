import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../contracts/chart_contracts.dart';
import 'drawing_models.dart';

/// Long / Short position tool (TradingView style).
///
/// Points: [0] entry (left time, entry price), [1] target (right time,
/// target price), [2] stop (right time, stop price).
class PositionTool {
  PositionTool._();

  // TradingView position-tool colours.
  static const Color profit = Color(0xFF089981);
  static const Color loss = Color(0xFFF23645);
  static const Color entryLine = Color(0xFF787B86);
  static const Color pill = Color(0xFF2A2E39);

  static bool isPosition(DrawingType t) =>
      t == DrawingType.longPosition || t == DrawingType.shortPosition;

  static double pipSize(int precision) =>
      math.pow(10, -(precision - 1)).toDouble();

  /// Default shape created by a single tap at [pos] (risk : reward = 1 : 2).
  static List<DrawingPoint> defaults(
    DrawingType type,
    Offset pos,
    ChartCoordinateMapper map,
  ) {
    final plot = map.plotRect;
    final rightTime = map.xToTime(pos.dx + plot.width * 0.28);
    final entryTime = map.xToTime(pos.dx);
    final entry = map.yToPrice(pos.dy);
    final up = map.yToPrice(pos.dy - plot.height * 0.12);
    final down = map.yToPrice(pos.dy + plot.height * 0.06);
    final long = type == DrawingType.longPosition;
    return [
      DrawingPoint(time: entryTime, price: entry),
      DrawingPoint(time: rightTime, price: long ? up : down),
      DrawingPoint(time: rightTime, price: long ? down : up),
    ];
  }

  /// Bounding rect in pixels (target ↔ stop, entry-left ↔ right edge).
  static Rect rect(DrawingShape s, ChartCoordinateMapper map) {
    final x0 = map.timeToX(s.points[0].time);
    final x1 = map.timeToX(s.points[1].time);
    final yT = map.priceToY(s.points[1].price);
    final yS = map.priceToY(s.points[2].price);
    return Rect.fromLTRB(
      math.min(x0, x1),
      math.min(yT, yS),
      math.max(x0, x1),
      math.max(yT, yS),
    );
  }

  /// Applies a handle drag. [idx]: 0 entry, 1 target, 2 stop.
  static List<DrawingPoint> dragHandle({
    required DrawingType type,
    required List<DrawingPoint> start,
    required int idx,
    required DrawingPoint to,
    required int precision,
  }) {
    final long = type == DrawingType.longPosition;
    final m = pipSize(precision);
    final pts = List<DrawingPoint>.from(start);
    final entry = start[0].price;

    if (idx == 0) {
      final rightTime = start[1].time;
      final t = math.min(to.time, rightTime - 60);
      final lo = long ? start[2].price : start[1].price;
      final hi = long ? start[1].price : start[2].price;
      final p = to.price.clamp(lo + m, hi - m).toDouble();
      pts[0] = DrawingPoint(time: t, price: p);
      return pts;
    }

    final rightTime = math.max(to.time, start[0].time + 60);
    if (idx == 1) {
      final p = long ? math.max(to.price, entry + m) : math.min(to.price, entry - m);
      pts[1] = DrawingPoint(time: rightTime, price: p);
      pts[2] = DrawingPoint(time: rightTime, price: start[2].price);
    } else {
      final p = long ? math.min(to.price, entry - m) : math.max(to.price, entry + m);
      pts[2] = DrawingPoint(time: rightTime, price: p);
      pts[1] = DrawingPoint(time: rightTime, price: start[1].price);
    }
    return pts;
  }

  static void paint(
    Canvas canvas,
    ChartCoordinateMapper map,
    DrawingShape s, {
    required bool selected,
  }) {
    if (s.points.length < 3) return;
    final plot = map.plotRect;
    final prec = map.pricePrecision;
    final pip = pipSize(prec);

    final x0 = map.timeToX(s.points[0].time);
    final x1 = map.timeToX(s.points[1].time);
    final left = math.min(x0, x1);
    final right = math.max(x0, x1);
    final entry = s.points[0].price;
    final target = s.points[1].price;
    final stop = s.points[2].price;
    final yE = map.priceToY(entry);
    final yT = map.priceToY(target);
    final yS = map.priceToY(stop);

    // Zones
    canvas.drawRect(
      Rect.fromLTRB(left, math.min(yE, yT), right, math.max(yE, yT)),
      Paint()..color = profit.withAlpha(55),
    );
    canvas.drawRect(
      Rect.fromLTRB(left, math.min(yE, yS), right, math.max(yE, yS)),
      Paint()..color = loss.withAlpha(55),
    );

    // Edges
    final edge = Paint()
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(left, yT), Offset(right, yT), edge..color = profit);
    canvas.drawLine(Offset(left, yS), Offset(right, yS), edge..color = loss);
    canvas.drawLine(
      Offset(left, yE),
      Offset(right, yE),
      Paint()
        ..color = entryLine
        ..strokeWidth = 1.2,
    );

    final reward = (target - entry).abs();
    final risk = (entry - stop).abs();
    final rr = risk == 0 ? 0 : reward / risk;
    String pct(double d) =>
        '${(d / entry * 100).toStringAsFixed(2)}%';
    String pips(double d) => (d / pip).toStringAsFixed(1);

    final long = s.type == DrawingType.longPosition;
    final targetAbove = target > entry;

    // Target / Stop labels sit just outside their edges.
    _label(
      canvas,
      plot,
      'Target: ${target.toStringAsFixed(prec)} (${pct(reward)})  ${pips(reward)} pips',
      profit,
      Offset((left + right) / 2, targetAbove ? yT - 14 : yT + 14),
    );
    _label(
      canvas,
      plot,
      'Stop: ${stop.toStringAsFixed(prec)} (${pct(risk)})  ${pips(risk)} pips',
      loss,
      Offset((left + right) / 2, targetAbove ? yS + 14 : yS - 14),
    );
    // Risk / reward pill on the entry line.
    _label(
      canvas,
      plot,
      '${long ? 'Long' : 'Short'}  R:R ${rr.toStringAsFixed(2)}',
      pill,
      Offset((left + right) / 2, yE),
    );

    if (selected) {
      _handle(canvas, Offset(x0, yE));
      _handle(canvas, Offset(x1, yT));
      _handle(canvas, Offset(x1, yS));
    }
  }

  static void _label(
    Canvas canvas,
    Rect plot,
    String text,
    Color bg,
    Offset center,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 14;
    final h = tp.height + 8;
    var l = center.dx - w / 2;
    l = l.clamp(plot.left + 2, math.max(plot.left + 2, plot.right - w - 2)).toDouble();
    var t = center.dy - h / 2;
    t = t.clamp(plot.top + 2, math.max(plot.top + 2, plot.bottom - h - 2)).toDouble();
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), const Radius.circular(6)),
      Paint()..color = bg,
    );
    tp.paint(canvas, Offset(l + 7, t + 4));
  }

  static void _handle(Canvas canvas, Offset c) {
    canvas.drawCircle(c, 6, Paint()..color = Colors.white);
    canvas.drawCircle(
      c,
      6,
      Paint()
        ..color = const Color(0xFF16C784)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }
}
