import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/widgets/pool_trades_modal.dart';
import 'package:crm_app/pages/trade_pattern_analysis_page.dart';
import 'package:crm_app/pages/pamm_page.dart';
import 'package:crm_app/pages/mam_available_page.dart';

class _TestTradingAccount {
  const _TestTradingAccount();
  String get login => '991122';
  String get name => 'Live Test Account';
  String get balance => '1000.00';
  String get currency => 'USD';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PoolTradesModal displays supplied live positions and KPI metrics', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PoolTradesModal(
            poolLogin: '3503',
            poolName: 'MohanTest',
            initialPositions: [
              PoolOpenPosition(
                ticket: 'T-1',
                symbol: 'EURUSD',
                type: 'BUY',
                volume: '0.10',
                openPrice: '1.1000',
                currentPrice: '1.1010',
                profit: 10.0,
              ),
            ],
          ),
        ),
      ),
    );
    // Pump frames without waiting for infinite pulse animation to settle
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Live Open Positions'), findsOneWidget);
    expect(find.text('LIVE FEED'), findsOneWidget);
    expect(find.textContaining('Account 3503'), findsOneWidget);
    expect(find.text('FLOATING P/L'), findsOneWidget);
    expect(find.text('TOTAL VOLUME'), findsOneWidget);
    expect(find.text('OPEN ORDERS'), findsOneWidget);
    expect(find.text('ORDER TYPES'), findsOneWidget);
    expect(find.text('EURUSD'), findsOneWidget);
  });

  testWidgets('TradePatternAnalysisPage does not invent accounts when none are supplied', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: TradePatternAnalysisPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('No trading accounts available'), findsOneWidget);
    expect(find.textContaining('3503'), findsNothing);
    expect(find.text('MohanTest (PAMM Master)'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TradePatternAnalysisPage never shows sample analytics without live data', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: TradePatternAnalysisPage(
          accounts: [const _TestTradingAccount()],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('Live Test Account (991122)'), findsOneWidget);
    expect(find.text('Ultra Scalp (< 60s)'), findsNothing);
    expect(find.textContaining('MohanTest'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MamAvailablePage displays an honest empty state instead of mock pools', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MamAvailablePage()));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('No live Master Pools available'), findsOneWidget);
    expect(find.text('Quantum Hyper-Scalp'), findsNothing);
    expect(find.text('+23.2%'), findsNothing);
    expect(find.text('80.7%'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PammPage does not expose fabricated manager cards when live data is unavailable', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    String? navigatedPage;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PammPage(
            onSelectPage: (page) => navigatedPage = page,
          ),
        ),
      ),
    );
    // The app must not expose sample manager accounts when the live API is
    // unavailable. The loading skeleton is allowed briefly, then the page
    // should resolve to its honest empty state.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(find.text('MohanTest'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Details'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Details'), findsNothing);
    expect(find.text('MohanTest'), findsNothing);
    expect(navigatedPage, isNull);
  });
}
