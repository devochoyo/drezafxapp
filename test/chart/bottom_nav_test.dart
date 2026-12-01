import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drezafx/screens/common/dz_widgets.dart';

void main() {
  testWidgets('DzBottomNav shows 4 items and fires callbacks', (tester) async {
    var watchlist = 0, alerts = 0, chart = 0, settings = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DzBottomNav(
            currentIndex: 0,
            onWatchlist: () => watchlist++,
            onAlerts: () => alerts++,
            onChart: () => chart++,
            onSettings: () => settings++,
          ),
        ),
      ),
    );

    expect(find.text('Watchlist'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('Chart'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('History'), findsNothing);

    await tester.tap(find.text('Watchlist'));
    await tester.tap(find.text('Alerts'));
    await tester.tap(find.text('Chart'));
    await tester.tap(find.text('Settings'));
    await tester.pump();

    expect(watchlist, 1);
    expect(alerts, 1);
    expect(chart, 1);
    expect(settings, 1);
  });
}
