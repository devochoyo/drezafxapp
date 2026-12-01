import 'package:drezafx/chart/drawing/drawing_models.dart';
import 'package:drezafx/chart/drawing/position_tool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pts = [
    DrawingPoint(time: 1000, price: 1.1000),
    DrawingPoint(time: 5000, price: 1.1100),
    DrawingPoint(time: 5000, price: 1.0950),
  ];

  test('pip size follows price precision', () {
    expect(PositionTool.pipSize(5), closeTo(0.0001, 1e-12));
    expect(PositionTool.pipSize(3), closeTo(0.01, 1e-12));
  });

  test('long: target cannot go below entry, stop cannot go above', () {
    final t = PositionTool.dragHandle(
      type: DrawingType.longPosition,
      start: pts,
      idx: 1,
      to: const DrawingPoint(time: 6000, price: 1.0900),
      precision: 5,
    );
    expect(t[1].price, greaterThan(t[0].price));
    expect(t[1].time, 6000);
    expect(t[2].time, 6000);

    final s = PositionTool.dragHandle(
      type: DrawingType.longPosition,
      start: pts,
      idx: 2,
      to: const DrawingPoint(time: 5000, price: 1.2000),
      precision: 5,
    );
    expect(s[2].price, lessThan(s[0].price));
  });

  test('position shapes round-trip and need 3 points', () {
    final shape = DrawingShape(
      id: 'p1',
      type: DrawingType.shortPosition,
      points: pts,
      style: DrawingStyle.defaultsFor(DrawingType.shortPosition),
    );
    final back = DrawingShape.tryFromJson(shape.toJson());
    expect(back?.points.length, 3);
    final bad = shape.toJson()..['pts'] = (shape.toJson()['pts'] as List).take(2).toList();
    expect(DrawingShape.tryFromJson(bad), isNull);
  });
}
