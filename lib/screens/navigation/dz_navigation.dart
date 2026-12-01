import 'dart:async';
import 'package:flutter/material.dart';
import '../../chart/screen/chart_screen.dart';
import '../alarm/active_alarm_screen.dart';
import '../contracts/stage2_contracts.dart';
import '../dashboard/dashboard_screen.dart';
import '../history/alert_history_screen.dart';
import '../settings/settings_screen.dart';
import '../watchlist/pairs_screen.dart';
import '../watchlist/watchlist_screen.dart';

/// Central navigation for the combined screen set.
///
/// Structure: the Watchlist is the ROOT route. Alerts, Chart and Settings are
/// pushed on top of it (fade transition) and switch between each other with
/// pushReplacement, so the stack never grows beyond Watchlist + one tab.
/// Pairs and History are pushed on top of whatever is showing. Active Alarm
/// is pushed on top of everything.
///
/// Each method keeps the [NavigatorState] instead of the caller's context, so
/// the callbacks still work after the calling screen was replaced.
class DzNav {
  DzNav._();

  static Route<T> _fade<T>(Widget page) => PageRouteBuilder<T>(
        pageBuilder: (_, __, ___) => page,
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      );

  static void _show(NavigatorState nav, Widget page, bool replace) {
    if (replace) {
      nav.pushReplacement(_fade<void>(page));
    } else {
      nav.push(_fade<void>(page));
    }
  }

  /// Back to the Watchlist (root), closing every other screen.
  static void home(BuildContext context) =>
      Navigator.of(context).popUntil((r) => r.isFirst);

  /// Opens Alerts from the Watchlist, or switches to it from another tab.
  static void alerts(BuildContext context, {bool replace = false}) {
    final nav = Navigator.of(context);
    _show(
      nav,
      DashboardScreen(
        onOpenHome: () => home(nav.context),
        onOpenChart: () => chart(nav.context, replace: true),
        onOpenSettings: () => settings(nav.context, replace: true),
      ),
      replace,
    );
  }

  /// Opens Chart from the Watchlist, or switches to it from another tab.
  /// [symbol] (e.g. "EURUSD") opens the chart on that pair.
  static void chart(
    BuildContext context, {
    bool replace = false,
    String? symbol,
  }) {
    final nav = Navigator.of(context);
    _show(
      nav,
      ChartScreen(
        initialSymbol: symbol,
        onOpenHome: () => home(nav.context),
        onOpenAlerts: () => alerts(nav.context, replace: true),
        onOpenSettings: () => settings(nav.context, replace: true),
      ),
      replace,
    );
  }

  /// Opens Settings from the Watchlist, or switches to it from another tab.
  static void settings(BuildContext context, {bool replace = false}) {
    final nav = Navigator.of(context);
    _show(
      nav,
      SettingsScreen(
        onOpenHome: () => home(nav.context),
        onOpenAlerts: () => alerts(nav.context, replace: true),
        onOpenChart: () => chart(nav.context, replace: true),
        onOpenHistory: () => history(nav.context),
      ),
      replace,
    );
  }

  /// Opens Alert History (a row inside Settings, not a bottom-bar tab).
  static void history(BuildContext context) {
    final nav = Navigator.of(context);
    _show(nav, const AlertHistoryScreen(), false);
  }

  /// Opens the Pairs screen (search and add pairs to the watchlist).
  static void pairs(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PairsScreen()),
    );
  }

  /// Opens the Active Alarm screen for [event] (also handles Alarm Stopped).
  /// "View Alert History" returns to the Watchlist, then opens History.
  static Future<void> alarm(BuildContext context, AlarmEvent event) {
    final nav = Navigator.of(context);
    return nav.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: alarmRouteName),
        fullscreenDialog: true,
        builder: (_) => ActiveAlarmScreen(
          initialEvent: event,
          onBackToDashboard: () => nav.popUntil((r) => r.isFirst),
          onViewHistory: () {
            nav.popUntil((r) => r.isFirst);
            history(nav.context);
          },
        ),
      ),
    );
  }

  static const alarmRouteName = '/active_alarm';
}

/// The Watchlist with Alerts/Chart/Settings/Pairs wired. USE THIS as the
/// app's `home`.
class DrezaFxHome extends StatelessWidget {
  const DrezaFxHome({super.key});

  @override
  Widget build(BuildContext context) => WatchlistScreen(
        onOpenAlerts: () => DzNav.alerts(context),
        onOpenChart: () => DzNav.chart(context),
        onOpenSettings: () => DzNav.settings(context),
        onOpenPair: (symbol) => DzNav.chart(context, symbol: symbol),
        onAddPairs: () => DzNav.pairs(context),
      );
}

/// Opens the Active Alarm screen whenever [AlarmGateway.watchActiveAlarm]
/// emits a ringing alarm and none is shown yet. It adds no audio or detection
/// logic. Place it in `MaterialApp.builder`, below [Stage2Services]:
///
/// ```dart
/// MaterialApp(
///   navigatorKey: navKey,
///   builder: (c, child) => AlarmRouteCoordinator(navigatorKey: navKey, child: child!),
///   home: const DrezaFxHome(),
/// )
/// ```
/// The stage-2/screen services must sit ABOVE the MaterialApp.
class AlarmRouteCoordinator extends StatefulWidget {
  const AlarmRouteCoordinator({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AlarmRouteCoordinator> createState() => _AlarmRouteCoordinatorState();
}

class _AlarmRouteCoordinatorState extends State<AlarmRouteCoordinator> {
  StreamSubscription<AlarmEvent?>? _sub;
  AlarmGateway? _gateway;
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final g = Stage2Services.of(context).alarms;
    if (_gateway == g) return;
    _gateway = g;
    _sub?.cancel();
    _sub = g.watchActiveAlarm().listen(_onAlarm, onError: (_) {});
  }

  void _onAlarm(AlarmEvent? e) {
    if (e == null || _shown) return;
    final navContext = widget.navigatorKey.currentContext;
    if (navContext == null) return;
    _shown = true;
    DzNav.alarm(navContext, e).whenComplete(() => _shown = false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
