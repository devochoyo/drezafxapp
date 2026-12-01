import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/currency_pair.dart';
import '../../services/app_services.dart';
import '../common/dz_theme.dart';
import '../common/dz_widgets.dart';
import '../common/pair_utils.dart';

/// Opened from the + icon on the Watchlist. Search any pair and add it with
/// the circular + button; an added pair shows a tick. Tapping the tick again
/// removes the pair. Adding shows a short animated success dialog.
class PairsScreen extends StatefulWidget {
  const PairsScreen({super.key});

  @override
  State<PairsScreen> createState() => _PairsScreenState();
}

class _PairsScreenState extends State<PairsScreen> {
  final _watchlist = AppServices.instance.watchlist;
  final _query = TextEditingController();

  StreamSubscription<List<CurrencyPair>>? _sub;
  final Set<String> _added = {};
  bool _loaded = false;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _sub = _watchlist.watchWatchlist().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _added
            ..clear()
            ..addAll(list.map((p) => p.symbol));
          _loaded = true;
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => _loaded = true);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ));
  }

  /// Matches "gbp", "GBPJPY", "GBP/JPY", "gold", "us dollar" ...
  List<CurrencyPair> _filtered() {
    final all = CurrencyPair.supported;
    final tokens = _filter
        .toLowerCase()
        .split(RegExp(r'[\s/\-]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return all;
    return [
      for (final p in all)
        if (_matches(p, tokens)) p,
    ];
  }

  bool _matches(CurrencyPair p, List<String> tokens) {
    final haystack =
        '${p.symbol} ${p.displayName} ${pairName(p.symbol)}'.toLowerCase();
    return tokens.every((t) => haystack.contains(t));
  }

  Future<void> _toggle(CurrencyPair pair) async {
    final isAdded = _added.contains(pair.symbol);
    try {
      if (isAdded) {
        await _watchlist.remove(pair);
        if (mounted) _snack('${pair.displayName} removed from watchlist');
      } else {
        await _watchlist.add(pair);
        if (mounted) _showAddedDialog(context, pair);
      }
    } catch (_) {
      if (mounted) _snack('Could not update your watchlist');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairs = _filtered();

    Widget list;
    if (!_loaded) {
      list = const SizedBox.shrink();
    } else if (pairs.isEmpty) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text('No pairs match "${_filter.trim()}".',
              textAlign: TextAlign.center,
              style: DzText.body(color: DzColors.text2)),
        ),
      );
    } else {
      list = ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: pairs.length,
        itemBuilder: (context, i) {
          final p = pairs[i];
          return _PairTile(
            key: ValueKey(p.symbol),
            pair: p,
            added: _added.contains(p.symbol),
            onToggle: () => _toggle(p),
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: DzColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 20, 8),
              child: Row(
                children: [
                  DzCircleIconButton(
                    icon: Icons.arrow_back,
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text('Add Pairs', style: DzText.screenTitle()),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _query,
                onChanged: (v) => setState(() => _filter = v),
                style: DzText.body(),
                cursorColor: DzColors.accent,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search pairs (EUR, GBPJPY, gold...)',
                  hintStyle: DzText.body(color: DzColors.text2),
                  prefixIcon: const Icon(Icons.search, color: DzColors.text2),
                  suffixIcon: _filter.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close,
                              size: 20, color: DzColors.text2),
                          tooltip: 'Clear',
                          onPressed: () {
                            _query.clear();
                            setState(() => _filter = '');
                          },
                        ),
                  filled: true,
                  fillColor: DzColors.elevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            Expanded(child: list),
          ],
        ),
      ),
    );
  }
}

/// One search result: pair name and the circular + / tick button.
class _PairTile extends StatelessWidget {
  const _PairTile({
    super.key,
    required this.pair,
    required this.added,
    required this.onToggle,
  });

  final CurrencyPair pair;
  final bool added;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: DzColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: added ? DzColors.accent : DzColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(pair.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DzText.pair()),
                const SizedBox(height: 2),
                Text(pairName(pair.symbol),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DzText.caption()),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _AddButton(added: added, onTap: onToggle),
        ],
      ),
    );
  }
}

/// Circle with + (not added) that becomes a green tick once added.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.added, required this.onTap});
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: added ? 'Remove from watchlist' : 'Add to watchlist',
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: added ? DzColors.accent : DzColors.elevated,
                border: Border.all(
                  color: added ? DzColors.accent : DzColors.border,
                  width: 1.5,
                ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  added ? Icons.check : Icons.add,
                  key: ValueKey<bool>(added),
                  size: 22,
                  color: added ? DzColors.onAccent : DzColors.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated "added" dialog. It closes itself after a moment, or earlier when
/// the user taps outside it, so several pairs can be added one after another.
void _showAddedDialog(BuildContext context, CurrencyPair pair) {
  final nav = Navigator.of(context, rootNavigator: true);
  var closed = false;
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Added',
    barrierColor: Colors.black.withAlpha(171),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => _AddedDialog(pair: pair),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: anim.drive(CurveTween(curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
  ).whenComplete(() => closed = true);

  Future<void>.delayed(const Duration(milliseconds: 1500), () {
    if (!closed && nav.mounted) nav.pop();
  });
}

class _AddedDialog extends StatelessWidget {
  const _AddedDialog({required this.pair});
  final CurrencyPair pair;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: DzColors.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: DzColors.border),
        ),
        child: Container(
          width: 280,
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Soft ring grows out while the tick pops in.
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) => Container(
                  width: 92,
                  height: 92,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: DzColors.accent
                        .withAlpha((46 * t).round().clamp(0, 255)),
                  ),
                  child: child,
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.elasticOut,
                  builder: (context, t, child) =>
                      Transform.scale(scale: t, child: child),
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: const BoxDecoration(
                      color: DzColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check,
                        size: 40, color: DzColors.onAccent),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Added to Watchlist',
                  textAlign: TextAlign.center,
                  style: DzText.sheetTitle()),
              const SizedBox(height: 6),
              Text(pair.displayName,
                  textAlign: TextAlign.center,
                  style: DzText.body(color: DzColors.accent, w: FontWeight.w700)
                      .copyWith(fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}
