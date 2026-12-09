import 'package:crm_app/pages/market_insights_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Market Insights tabs show the selected live-data sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MarketInsightsPage(
          loadMarketSessions: () async => [
            {
              'symbol': 'EURUSD',
              'category': 'forex',
              'sessions': [
                {'day': 'Monday', 'open': '09:00', 'close': '17:00'},
              ],
            },
          ],
          embedBuilder: (context, html, height) => Container(
            alignment: Alignment.center,
            child: Text(
              html.contains('embed-widget-events')
                  ? 'Calendar embed'
                  : html.contains('embed-widget-timeline')
                  ? 'Events embed'
                  : 'Analytics embed',
            ),
          ),
        ),
      ),
    );

    expect(find.text('Financial Calendar'), findsOneWidget);
    expect(find.text('Economic Calendar'), findsOneWidget);
    expect(find.text('Calendar embed'), findsOneWidget);

    await tester.drag(find.byType(TabBar), const Offset(250, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analytics'));
    await tester.pumpAndSettle();
    expect(find.text('Market analysis'), findsOneWidget);

    await tester.ensureVisible(find.text('Events'));
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('Market Events'), findsOneWidget);
    expect(find.text('Events embed'), findsOneWidget);

    await tester.ensureVisible(find.text('Market Timing'));
    await tester.tap(find.text('Market Timing'));
    await tester.pumpAndSettle();
    expect(find.text('All Symbol Trading Hours'), findsOneWidget);
    expect(find.text('EURUSD'), findsOneWidget);
    expect(find.text('09:00 – 17:00'), findsOneWidget);
  });
}
