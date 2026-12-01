import 'package:drezafx/chart/contracts/chart_contracts.dart';
import 'package:drezafx/services/chart_replay_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2025-01-01 00:00 UTC.
const _base = 1735689600;

class _FakeData implements ChartDataService {
  _FakeData(this.m1);
  final List<Candle> m1;

  @override
  Future<List<Candle>> loadInitial(String symbol, ChartTimeframe timeframe,
          {int count = 500}) async =>
      timeframe == ChartTimeframe.m1 ? m1 : const [];

  @override
  Future<List<Candle>> loadOlder(String symbol, ChartTimeframe timeframe,
          {required int beforeTime, int count = 500}) async =>
      const [];

  @override
  Stream<Candle> watchLive(String symbol, ChartTimeframe timeframe) =>
      const Stream.empty();

  @override
  Stream<ChartLinkState> get linkState => const Stream.empty();

  @override
  Future<double?> previousDailyClose(String symbol) async => null;

  @override
  Future<void> dispose() async {}
}

List<Candle> _series(int n) => [
      for (var i = 0; i < n; i++)
        Candle(
          time: _base + i * 60,
          open: 100.0 + i,
          high: 101.0 + i,
          low: 99.0 + i,
          close: 100.5 + i,
        ),
    ];

void main() {
  test('replay composes every timeframe from the same clock', () async {
    final svc = ChartReplayService(data: _FakeData(_series(181)));
    svc.beginSelecting();
    await svc.start('EURUSD', _base + 90 * 60);
    expect(svc.isActive, isTrue);
    expect(svc.playing, isFalse);

    // 90 M1 candles revealed.
    final m1 = svc.compose(const [], ChartTimeframe.m1);
    expect(m1.last.time, _base + 89 * 60);

    // H1: the forming 01:00 candle holds M1 candles 60..89.
    final h1 = svc.compose(const [], ChartTimeframe.h1);
    expect(h1.length, 1); // only the forming 01:00 candle (no history given)
    final forming = h1.last;
    expect(forming.time, _base + 3600);
    expect(forming.open, 160.0);
    expect(forming.low, 159.0);
    expect(forming.high, 190.0);
    expect(forming.close, 189.5);
    // Same clock: same last close on both timeframes.
    expect(m1.last.close, forming.close);

    // Step one H1 bar → closes the 01:00 candle.
    svc.stepForward(ChartTimeframe.h1);
    expect(svc.cursorTime, _base + 119 * 60);
    final h1b = svc.compose(const [], ChartTimeframe.h1);
    expect(h1b.last.close, 219.5);
    expect(
      svc.compose(const [], ChartTimeframe.m5).last.close,
      h1b.last.close,
    );

    svc.stop();
    expect(svc.inReplayMode, isFalse);
    svc.dispose();
  });

  test('speed and play state survive timeframe composition', () async {
    final svc = ChartReplayService(data: _FakeData(_series(181)));
    svc.beginSelecting();
    await svc.start('EURUSD', _base + 60 * 60);
    svc.setSpeed(5);
    svc.compose(const [], ChartTimeframe.h4);
    svc.compose(const [], ChartTimeframe.mn1);
    expect(svc.speed, 5);
    expect(svc.isActive, isTrue);
    svc.stop();
    svc.dispose();
  });
}
