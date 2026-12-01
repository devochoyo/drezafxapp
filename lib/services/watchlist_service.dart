import 'dart:async';

import '../models/currency_pair.dart';
import 'background_monitoring_service.dart';
import 'storage_service.dart';

/// The pairs the user follows on the Watchlist screen.
///
/// The list is saved through [StorageService]. Every pair on it is also
/// handed to the monitoring service ([BackgroundMonitoringService.watchPair])
/// so its live price keeps flowing even when no alert uses that pair.
class WatchlistService {
  WatchlistService(this._storage, this._monitoring);

  final StorageService _storage;
  final BackgroundMonitoringService _monitoring;

  final _changes = StreamController<void>.broadcast();

  // Add/remove read the list, change it and write it back. They run one
  // after another so two quick taps cannot overwrite each other.
  Future<void> _queue = Future.value();

  Future<void> _serialize(Future<void> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.catchError((_) {});
    return next;
  }

  /// Emits the current watchlist now and again after every change.
  Stream<List<CurrencyPair>> watchWatchlist() async* {
    yield await getWatchlist();
    yield* _changes.stream.asyncMap((_) => getWatchlist());
  }

  /// Pairs in the order they were added. Unreadable entries are skipped.
  Future<List<CurrencyPair>> getWatchlist() async {
    final symbols = await _storage.getWatchlist();
    return [
      for (final s in symbols)
        if (CurrencyPair.tryParse(s) != null) CurrencyPair.tryParse(s)!,
    ];
  }

  Future<void> add(CurrencyPair pair) => _serialize(() async {
        final symbols = await _storage.getWatchlist();
        if (symbols.contains(pair.symbol)) return;
        symbols.add(pair.symbol);
        await _storage.saveWatchlist(symbols);
        _monitoring.watchPair(pair);
        _changes.add(null);
      });

  Future<void> remove(CurrencyPair pair) => _serialize(() async {
        final symbols = await _storage.getWatchlist();
        if (!symbols.remove(pair.symbol)) return;
        await _storage.saveWatchlist(symbols);
        _monitoring.unwatchPair(pair);
        _changes.add(null);
      });

  /// Tells the monitoring service to keep every watchlist pair subscribed.
  /// Safe to call repeatedly. The service forgets extra pairs when it
  /// restarts, so the Watchlist screen calls this when it opens and when the
  /// market connection comes up.
  Future<void> syncMonitoring() async {
    for (final pair in await getWatchlist()) {
      _monitoring.watchPair(pair);
    }
  }

  Future<void> dispose() => _changes.close();
}
