import 'dart:async';

import 'package:flutter/foundation.dart';

import '../chart/contracts/chart_contracts.dart';

enum ReplayPhase {
  /// No replay.
  off,

  /// User is positioning the start line (chart is still live).
  selecting,

  /// Fetching the 1-minute candles the replay is driven by.
  loading,

  /// Replay is active (playing or paused).
  active,
}

/// Bar-replay engine.
///
/// The replay clock is driven by **1-minute candles**, independent of the
/// chart timeframe. Every timeframe is composed from the same clock, so
/// switching timeframe while replaying never resets or moves the replay:
///
///  * candles of the chosen timeframe that closed before the forming bucket
///    come from that timeframe's own real history;
///  * the forming candle is aggregated from the revealed 1-minute candles.
///
/// One step = one 1-minute candle. Speed 1x = 1 step per second.
class ChartReplayService extends ChangeNotifier {
  ChartReplayService({required ChartDataService data}) : _data = data;

  final ChartDataService _data;

  static const List<double> speeds = [0.5, 1, 2, 5, 10];

  /// Max 1-minute pages (5000 candles each) fetched for one replay.
  static const int _maxPages = 10;

  ReplayPhase _phase = ReplayPhase.off;
  bool _playing = false;
  double _speed = 1;
  String? _symbol;
  int _startTime = 0;
  int _idx = 0; // number of revealed M1 candles
  List<Candle> _m1 = const [];
  Timer? _timer;
  String? _notice;
  int _gen = 0;
  bool _disposed = false;

  // ---- state ------------------------------------------------------------

  ReplayPhase get phase => _phase;
  bool get isSelecting => _phase == ReplayPhase.selecting;
  bool get isLoading => _phase == ReplayPhase.loading;

  /// True while replay data drives the chart.
  bool get isActive => _phase == ReplayPhase.active;

  /// True when the replay owns the chart (loading or active).
  bool get ownsChart =>
      _phase == ReplayPhase.loading || _phase == ReplayPhase.active;

  /// True in any non-off phase (UI shows the replay controls).
  bool get inReplayMode => _phase != ReplayPhase.off;

  bool get playing => _playing;
  double get speed => _speed;
  String? get symbol => _symbol;

  /// Epoch seconds where the replay started (the cut line at start).
  int get startTime => _startTime;

  /// Message for the UI (e.g. start was clamped to available data).
  String? get notice => _notice;

  bool get atEnd => isActive && _idx >= _m1.length;

  /// Epoch seconds (UTC) of the last revealed 1-minute candle, or null.
  int? get cursorTime => (isActive && _idx > 0) ? _m1[_idx - 1].time : null;

  // ---- lifecycle --------------------------------------------------------

  void beginSelecting() {
    if (_phase != ReplayPhase.off) return;
    _phase = ReplayPhase.selecting;
    _notice = null;
    notifyListeners();
  }

  void cancelSelecting() {
    if (_phase != ReplayPhase.selecting) return;
    _phase = ReplayPhase.off;
    notifyListeners();
  }

  /// Loads the 1-minute data and starts the replay (paused) at [startTime].
  Future<void> start(String symbol, int startTime) async {
    if (_phase != ReplayPhase.selecting) return;
    final gen = ++_gen;
    _phase = ReplayPhase.loading;
    _symbol = symbol.toUpperCase();
    _startTime = startTime;
    _notice = null;
    _playing = false;
    notifyListeners();

    try {
      // Earliest data needed: start of the weekly bucket holding the start,
      // so forming candles of every timeframe (up to 1W) are exact.
      final needFrom = ChartTimeframe.w1.bucketStart(startTime);

      final pages = <List<Candle>>[];
      var list = await _data.loadInitial(
        _symbol!,
        ChartTimeframe.m1,
        count: 5000,
      );
      if (gen != _gen || _disposed) return;
      pages.add(list);
      var oldest = list.isEmpty ? null : list.first.time;
      var fetched = 1;
      while (oldest != null && oldest > needFrom && fetched < _maxPages) {
        final older = await _data.loadOlder(
          _symbol!,
          ChartTimeframe.m1,
          beforeTime: oldest,
          count: 5000,
        );
        if (gen != _gen || _disposed) return;
        if (older.isEmpty) break;
        pages.add(older);
        oldest = older.first.time;
        fetched++;
      }

      final map = <int, Candle>{};
      for (final p in pages) {
        for (final c in p) {
          map[c.time] = c;
        }
      }
      final keys = map.keys.toList()..sort();
      final all = [for (final k in keys) map[k]!];
      // Drop the still-forming live minute so replay data is closed only.
      if (all.isNotEmpty) all.removeLast();

      if (all.isEmpty) {
        throw const ChartDataException('No 1-minute data for replay.');
      }

      var effectiveStart = startTime;
      if (all.first.time > startTime) {
        // Requested start older than the data we could fetch.
        effectiveStart = all.first.time;
        _notice = 'Start moved to the earliest available data.';
      }
      // Need a little history before the cut for context.
      var idx = _firstIndexAtOrAfter(all, effectiveStart);
      if (idx <= 0) idx = 1;
      if (idx >= all.length) {
        throw const ChartDataException(
          'Pick an earlier point to start the replay.',
        );
      }

      _m1 = all;
      _idx = idx;
      _startTime = all[idx - 1].time + 60;
      _phase = ReplayPhase.active;
      notifyListeners();
    } catch (e) {
      if (gen != _gen || _disposed) return;
      _m1 = const [];
      _idx = 0;
      _phase = ReplayPhase.selecting;
      _notice = e is ChartDataException ? e.message : e.toString();
      notifyListeners();
    }
  }

  /// Leaves replay completely (chart goes back to live).
  void stop() {
    _gen++;
    _timer?.cancel();
    _timer = null;
    _playing = false;
    _phase = ReplayPhase.off;
    _m1 = const [];
    _idx = 0;
    _notice = null;
    notifyListeners();
  }

  // ---- transport --------------------------------------------------------

  void play() {
    if (!isActive || _playing || atEnd) return;
    _playing = true;
    _schedule();
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  void togglePlay() => _playing ? pause() : play();

  void setSpeed(double s) {
    if (_speed == s) return;
    _speed = s;
    if (_playing) _schedule();
    notifyListeners();
  }

  /// Advances to the close of the current bar of [tf] (one bar of the
  /// chart's own timeframe), pausing playback.
  void stepForward(ChartTimeframe tf) {
    if (!isActive || atEnd) return;
    pause();
    final last = _m1[_idx - 1];
    final target = tf.bucketStart(last.time) + _bucketLength(tf, last.time);
    var next = _idx;
    while (next < _m1.length && _m1[next].time < target) {
      next++;
    }
    if (next == _idx) next = _idx + 1;
    _idx = next.clamp(0, _m1.length).toInt();
    notifyListeners();
  }

  int _bucketLength(ChartTimeframe tf, int epoch) {
    if (tf == ChartTimeframe.mn1) {
      final d = DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true);
      final next = DateTime.utc(d.year, d.month + 1).millisecondsSinceEpoch;
      return next ~/ 1000 - tf.bucketStart(epoch);
    }
    return tf.seconds;
  }

  void _schedule() {
    _timer?.cancel();
    final ms = (1000 / _speed).round().clamp(40, 4000).toInt();
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) {
      if (!isActive || _idx >= _m1.length) {
        pause();
        return;
      }
      _idx++;
      if (_idx >= _m1.length) {
        _playing = false;
        _timer?.cancel();
        _timer = null;
      }
      notifyListeners();
    });
  }

  // ---- composing candles ------------------------------------------------

  /// Start of the bucket (of [tf]) that holds the replay start. Candles of
  /// [tf] before this are real history; everything from here on is built
  /// from the revealed 1-minute candles.
  int anchorBucket(ChartTimeframe tf) => tf.bucketStart(_startTime);

  /// Builds the candles to display for [tf]: real [history] (candles closed
  /// before [anchorBucket]) + candles aggregated from the revealed 1-minute
  /// candles. Returns [history] unchanged when replay is not active.
  List<Candle> compose(List<Candle> history, ChartTimeframe tf) {
    if (!isActive || _idx == 0) return history;

    final anchor = anchorBucket(tf);

    // Real history strictly before the anchor bucket.
    var lo = 0;
    var hi = history.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (history[mid].time < anchor) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final out = List<Candle>.from(history.sublist(0, lo));

    // Aggregate revealed M1 candles from the anchor bucket onwards.
    var k = _firstIndexAtOrAfter(_m1, anchor);
    if (k >= _idx) {
      k = _idx - 1;
    }
    int? curBucket;
    double o = 0, h = 0, l = 0, c = 0;
    for (; k < _idx; k++) {
      final m = _m1[k];
      final b = tf.bucketStart(m.time);
      if (curBucket != b) {
        if (curBucket != null) {
          out.add(Candle(time: curBucket, open: o, high: h, low: l, close: c));
        }
        curBucket = b;
        o = m.open;
        h = m.high;
        l = m.low;
      } else {
        if (m.high > h) h = m.high;
        if (m.low < l) l = m.low;
      }
      c = m.close;
    }
    if (curBucket != null) {
      out.add(Candle(time: curBucket, open: o, high: h, low: l, close: c));
    }
    return out;
  }

  static int _firstIndexAtOrAfter(List<Candle> list, int time) {
    var lo = 0;
    var hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].time < time) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _timer?.cancel();
    super.dispose();
  }
}
