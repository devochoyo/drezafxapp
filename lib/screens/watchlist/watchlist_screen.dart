import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/currency_pair.dart';
import '../../services/app_services.dart';
import '../common/dz_theme.dart';
import '../common/dz_widgets.dart';
import '../common/pair_utils.dart';
import '../contracts/screen_contracts.dart';
import '../dashboard/widgets/dashboard_widgets.dart';

/// First screen of the app. Lists the pairs the user added with their live
/// price (from [MarketPriceGateway.snapshots]; a missing price shows "—", it
/// is never invented). The arrow beside a price shows the direction of the
/// last price change.
///
/// * Tap a row: [onOpenPair] (opens the chart for that pair).
/// * Press and hold a row: a Remove button appears beside it.
/// * The + icon in the header: [onAddPairs] (opens the Pairs screen).
class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({
    super.key,
    this.onOpenAlerts,
    this.onOpenChart,
    this.onOpenSettings,
    this.onOpenPair,
    this.onAddPairs,
  });

  final VoidCallback? onOpenAlerts;
  final VoidCallback? onOpenChart;
  final VoidCallback? onOpenSettings;

  /// Called with the pair code, e.g. "EURUSD".
  final ValueChanged<String>? onOpenPair;
  final VoidCallback? onAddPairs;

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final _watchlist = AppServices.instance.watchlist;

  StreamSubscription<List<CurrencyPair>>? _listSub;
  StreamSubscription<MarketSnapshot>? _marketSub;
  MarketPriceGateway? _market;

  List<CurrencyPair>? _pairs;
  Object? _error;
  MarketSnapshot? _snapshot;
  MarketConnectionStatus? _lastStatus;

  /// Last price and the direction of its last change (1 up, -1 down).
  final Map<String, double> _lastPrice = {};
  final Map<String, int> _tick = {};

  /// The row whose Remove button is showing, if any.
  String? _removeSymbol;

  @override
  void initState() {
    super.initState();
    _listSub = _watchlist.watchWatchlist().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _pairs = list;
          _error = null;
          if (_removeSymbol != null &&
              !list.any((p) => p.symbol == _removeSymbol)) {
            _removeSymbol = null;
          }
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = e);
      },
    );
    // Keep every watchlist pair subscribed in the monitoring service.
    _watchlist.syncMonitoring();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final market = ScreenServices.of(context).market;
    if (_market == market) return;
    _market = market;
    _marketSub?.cancel();
    _marketSub = market.snapshots.listen(
      _onSnapshot,
      onError: (Object e) {
        if (!mounted) return;
        setState(() => _snapshot = const MarketSnapshot(
              status: MarketConnectionStatus.error,
              errorMessage: 'Market data error. Prices may be unavailable.',
            ));
      },
    );
  }

  @override
  void dispose() {
    _listSub?.cancel();
    _marketSub?.cancel();
    super.dispose();
  }

  void _onSnapshot(MarketSnapshot s) {
    if (!mounted) return;
    if (s.prices.isEmpty) {
      _lastPrice.clear();
      _tick.clear();
    }
    for (final e in s.prices.entries) {
      final prev = _lastPrice[e.key];
      if (prev != null && e.value != prev) {
        _tick[e.key] = e.value > prev ? 1 : -1;
      }
      _lastPrice[e.key] = e.value;
    }
    // The monitoring service forgets extra pairs when it restarts, so send
    // them again whenever the connection comes up.
    if (s.status != _lastStatus) {
      _lastStatus = s.status;
      if (s.status == MarketConnectionStatus.connecting ||
          s.status == MarketConnectionStatus.connected) {
        _watchlist.syncMonitoring();
      }
    }
    setState(() => _snapshot = s);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _onRowTap(CurrencyPair pair) {
    if (_removeSymbol != null) {
      final sameRow = _removeSymbol == pair.symbol;
      setState(() => _removeSymbol = null);
      // First tap on the row that shows Remove only hides the button.
      if (sameRow) return;
    }
    widget.onOpenPair?.call(pair.symbol);
  }

  void _onRowLongPress(CurrencyPair pair) {
    HapticFeedback.mediumImpact();
    setState(() => _removeSymbol = pair.symbol);
  }

  Future<void> _remove(CurrencyPair pair) async {
    setState(() => _removeSymbol = null);
    try {
      await _watchlist.remove(pair);
      if (mounted) _snack('${pair.displayName} removed from watchlist');
    } catch (_) {
      if (mounted) _snack('Could not remove ${pair.displayName}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairs = _pairs;
    final prices = _snapshot?.prices ?? const <String, double>{};

    Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text('Could not load your watchlist.',
              textAlign: TextAlign.center,
              style: DzText.body(color: DzColors.danger)),
        ),
      );
    } else if (pairs == null) {
      body = const Center(
        child: CircularProgressIndicator(color: DzColors.accent),
      );
    } else if (pairs.isEmpty) {
      body = _WatchlistEmpty(onAdd: widget.onAddPairs);
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: pairs.length,
        itemBuilder: (context, i) {
          final p = pairs[i];
          return _PairRow(
            key: ValueKey(p.symbol),
            pair: p,
            price: prices[p.symbol],
            tick: _tick[p.symbol] ?? 0,
            removing: _removeSymbol == p.symbol,
            onTap: () => _onRowTap(p),
            onLongPress: () => _onRowLongPress(p),
            onRemove: () => _remove(p),
          );
        },
      );
    }

    final banner = _snapshot;
    return Scaffold(
      backgroundColor: DzColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(count: pairs?.length ?? 0, onAdd: widget.onAddPairs),
            if (banner != null && pairs != null && pairs.isNotEmpty)
              MarketStatusBanner(snapshot: banner, onRetry: _market?.retry),
            Expanded(child: body),
            DzBottomNav(
              currentIndex: 0,
              onAlerts: widget.onOpenAlerts,
              onChart: widget.onOpenChart,
              onSettings: widget.onOpenSettings,
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.count, required this.onAdd});
  final int count;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Watchlist', style: DzText.screenTitle()),
                if (count > 0) ...[
                  const SizedBox(height: 4),
                  Text(count == 1 ? '1 pair' : '$count pairs',
                      style: DzText.body(color: DzColors.text2)
                          .copyWith(fontSize: 15)),
                ],
              ],
            ),
          ),
          DzCircleIconButton(
            icon: Icons.add,
            tooltip: 'Add pairs',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// One watchlist row: pair name, live price and last-change arrow.
class _PairRow extends StatelessWidget {
  const _PairRow({
    super.key,
    required this.pair,
    required this.price,
    required this.tick,
    required this.removing,
    required this.onTap,
    required this.onLongPress,
    required this.onRemove,
  });

  final CurrencyPair pair;

  /// Live price; null = unknown (shows "—").
  final double? price;

  /// 1 = last change was up, -1 = down, 0 = no change seen yet.
  final int tick;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final symbol = pair.symbol;
    final hasPrice = price != null;
    final priceColor = !hasPrice
        ? DzColors.text2
        : tick > 0
            ? DzColors.accent
            : tick < 0
                ? DzColors.danger
                : DzColors.text;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: DzColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: removing ? DzColors.danger : DzColors.border,
          width: removing ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                if (!removing) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: DzColors.tint(DzColors.card, DzColors.accent, 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.show_chart,
                        size: 20, color: DzColors.accent),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pairDisplay(symbol),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DzText.pair()),
                      const SizedBox(height: 2),
                      Text(pairName(symbol),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DzText.caption()),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (!removing && hasPrice && tick != 0)
                  Icon(
                    tick > 0 ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    size: 28,
                    color: priceColor,
                  ),
                Text(
                  hasPrice ? formatPrice(price!, symbol) : '—',
                  style: DzText.cardPrice(color: priceColor),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.centerRight,
                  child: removing
                      ? Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: _RemoveButton(onPressed: onRemove),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DzColors.danger,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.delete_outline, size: 18, color: Colors.white),
              const SizedBox(width: 4),
              Text('Remove',
                  maxLines: 1,
                  style: DzText.button(color: Colors.white)
                      .copyWith(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _WatchlistEmpty extends StatelessWidget {
  const _WatchlistEmpty({required this.onAdd});
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: DzColors.card,
                shape: BoxShape.circle,
                border: Border.all(color: DzColors.border),
              ),
              child: const Icon(Icons.list_alt,
                  size: 38, color: DzColors.accent),
            ),
            const SizedBox(height: 24),
            Text('Your watchlist is empty',
                textAlign: TextAlign.center,
                style: DzText.sheetTitle().copyWith(fontSize: 22)),
            const SizedBox(height: 8),
            Text(
              'Add currency pairs to follow\ntheir live prices.',
              textAlign: TextAlign.center,
              style: DzText.body(color: DzColors.text2).copyWith(height: 1.4),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 220,
              child: DzPrimaryButton(
                label: 'Add Pairs',
                leading:
                    const Icon(Icons.add, size: 20, color: DzColors.onAccent),
                onPressed: onAdd,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
