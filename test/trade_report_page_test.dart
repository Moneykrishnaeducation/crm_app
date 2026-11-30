import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:crm_app/main.dart';

void main() {
  const reportAccounts = <BrokerAccount>[
    BrokerAccount(
      'Report Test',
      '52132132',
      '1:500',
      r'$1,000.00',
      r'$1,025.00',
      'Live MT5',
      server: 'VTIndex-MT5',
    ),
    BrokerAccount(
      'Demo Test',
      '3315',
      '1:500',
      r'$500.00',
      r'$500.00',
      'Demo MT5',
      server: 'VTIndex-Demo',
    ),
  ];

  Future<void> pumpUi(WidgetTester tester) async {
    // Some pages deliberately keep shimmer/pulse animations running.
    // Advance a bounded frame instead of waiting for every ticker to stop.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Widget buildTestableWidget({
    List<BrokerAccount>? accounts,
    String? selectedAccountLogin,
    ValueChanged<String>? onAccountChanged,
    VoidCallback? onBack,
    Brightness brightness = Brightness.light,
  }) {
    final resolvedAccounts = accounts ?? reportAccounts;
    return MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        scaffoldBackgroundColor: brightness == Brightness.dark
            ? const Color(0xFF0F172A)
            : const Color(0xFFF5F7FB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1658C9),
          brightness: brightness,
        ),
      ),
      home: TradeReportPage(
        accounts: resolvedAccounts,
        selectedAccountLogin: selectedAccountLogin ?? resolvedAccounts.first.login,
        onAccountChanged: onAccountChanged,
        onBack: onBack,
      ),
    );
  }

  group('TradeReportPage Comprehensive Fidelity & Interaction Tests', () {
    testWidgets('renders all visual components matching design reference', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      // 1. AppBar / Header
      expect(find.text('Trade Report'), findsOneWidget);
      expect(find.byIcon(LucideIcons.chevronLeft), findsOneWidget);

      // 2. Date Range Filter Row
      expect(find.text('Trade Time'), findsOneWidget);
      expect(find.textContaining(' - '), findsWidgets);
      expect(find.byIcon(LucideIcons.calendar), findsOneWidget);

      // 3. Hero Account Summary Card
      expect(find.text('MT5'), findsOneWidget);
      expect(find.textContaining('52132132'), findsOneWidget);
      expect(find.text('Account Balance (USD)'), findsOneWidget);
      expect(find.text('Account Equity (USD)'), findsOneWidget);
      expect(find.text('Total Credit (USD)'), findsOneWidget);

      // 4. Closed Order Statistics
      expect(find.text('Closed Order Statistics'), findsOneWidget);
      expect(find.text('Trade Volume (Million USD)'), findsOneWidget);
      expect(find.text('0.0000'), findsOneWidget);
      expect(find.text('Commissions'), findsOneWidget);
      expect(find.text('Trade Lots'), findsOneWidget);
      expect(find.text('Trade Count'), findsOneWidget);
      expect(find.text('Interest (USD)'), findsOneWidget);

      // 5. Order P&L & Total P&L Card
      expect(find.text('Order P&L (USD)'), findsOneWidget);
      expect(find.text('Position P&L'), findsOneWidget);
      expect(find.text('Closed P&L'), findsOneWidget);
      expect(find.text('Total P&L (USD)'), findsOneWidget);
      expect(find.text('Position Total P&L'), findsOneWidget);
      expect(find.text('Closed Total P&L'), findsOneWidget);

      // 6. Deposit / Withdraw 2x2 Grid Cards
      expect(find.text('Net Deposit (USD)'), findsOneWidget);
      expect(find.text('Deposit/Withdraw Count'), findsOneWidget);
      expect(find.text('Total Deposit (USD)'), findsOneWidget);
      expect(find.text('Total Withdraw (USD)'), findsOneWidget);

      // 7. Equity Curve Section
      expect(find.text('Equity Curve'), findsOneWidget);

      // 8. P&L Analysis Section
      expect(find.text('P&L Analysis'), findsOneWidget);
      expect(find.text('All Symbols'), findsWidgets);
      expect(find.text('Trade P&L breakdown'), findsOneWidget);
    });

    testWidgets('triggers pull-to-refresh without error', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      expect(find.byType(RefreshIndicator), findsOneWidget);

      // Fling down to trigger refresh indicator
      await tester.fling(find.byType(SingleChildScrollView), const Offset(0, 350), 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await pumpUi(tester);

      expect(find.text('Trade Report'), findsOneWidget);
    });

    testWidgets('toggles eye icon to obscure and reveal Net Deposit', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      // Initially eye is visible, value is 0.00
      expect(find.byIcon(LucideIcons.eye), findsOneWidget);
      expect(find.text('••••••'), findsNothing);

      // Tap eye icon to hide Net Deposit
      await tester.tap(find.byIcon(LucideIcons.eye));
      await pumpUi(tester);

      expect(find.byIcon(LucideIcons.eyeOff), findsOneWidget);
      expect(find.text('••••••'), findsOneWidget);

      // Tap again to restore
      await tester.tap(find.byIcon(LucideIcons.eyeOff));
      await pumpUi(tester);

      expect(find.byIcon(LucideIcons.eye), findsOneWidget);
      expect(find.text('••••••'), findsNothing);
    });

    testWidgets('does not treat local recentTrades as authoritative closed-trade analytics', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const account = BrokerAccount(
        'Analytics Test', '991122', '1:100', r'$1,000.00', r'$1,025.00', 'Live MT5',
        equityHistory: [1000, 1010, 1005, 1025],
        recentTrades: [
          BrokerTradeRecord(symbol: 'EURUSD', side: 'buy', volume: '0.10', closedAt: 'Today', profit: 25),
          BrokerTradeRecord(symbol: 'EURUSD', side: 'sell', volume: '0.10', closedAt: 'Yesterday', profit: -10),
        ],
      );

      await tester.pumpWidget(buildTestableWidget(accounts: const [account], selectedAccountLogin: '991122'));
      await pumpUi(tester);

      expect(find.text('No P&L data for this selection'), findsOneWidget);
      expect(find.text('No recent trades available.'), findsOneWidget);
      expect(find.text('EURUSD'), findsNothing);
    });

    testWidgets('Equity Curve shows an honest empty state when history is unavailable', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      expect(find.byKey(const Key('equity_curve_gesture')), findsOneWidget);
      expect(find.text('Equity history unavailable'), findsNothing);
      expect(find.text('Building equity history'), findsWidgets);
      expect(find.textContaining(r'$0.00 USD'), findsNothing);
    });

    testWidgets('P&L chart shows an honest empty state when trade data is unavailable', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      expect(find.byKey(const Key('pnl_chart_gesture')), findsOneWidget);
      expect(find.text('No P&L data for this selection'), findsOneWidget);
      expect(find.textContaining(r'$0.00 USD'), findsNothing);
    });

    testWidgets('symbol filter does not invent symbols when closed-trade data is unavailable', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      expect(find.text('All Symbols'), findsWidgets);

      // Tap dropdown button
      await tester.tap(find.text('All Symbols'));
      await pumpUi(tester);

      // Only the neutral filter is available until the API supplies symbols.
      expect(find.text('EURUSD'), findsNothing);
      expect(find.text('GBPUSD'), findsNothing);
      expect(find.text('XAUUSD'), findsNothing);
      expect(find.text('BTCUSD'), findsNothing);
      expect(find.text('USDJPY'), findsNothing);
      expect(find.text('All Symbols'), findsWidgets);
    });

    testWidgets('account switcher modal opens and selects account', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? selectedLogin;
      await tester.pumpWidget(buildTestableWidget(
        onAccountChanged: (login) => selectedLogin = login,
      ));
      await pumpUi(tester);

      // Tap account selector pill in Hero card
      await tester.tap(find.textContaining('52132132'));
      await pumpUi(tester);

      expect(find.text('Switch Trading Account'), findsOneWidget);
      expect(find.textContaining('3315'), findsOneWidget);

      // Select Demo account 3315
      await tester.tap(find.text('VTIndex-Demo - 3315'));
      await pumpUi(tester);

      expect(selectedLogin, equals('3315'));
      expect(find.textContaining('3315'), findsOneWidget);
      expect(find.textContaining('500.00'), findsWidgets); // Demo fixture values
    });

    testWidgets('date range filter picker modal opens and applies preset', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await pumpUi(tester);

      // Tap Trade Time row
      await tester.tap(find.text('Trade Time'));
      await pumpUi(tester);

      expect(find.text('Select Date Range'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Last 7 Days'), findsOneWidget);
      expect(find.text('This Month'), findsOneWidget);
      expect(find.text('Last 30 Days'), findsOneWidget);
      expect(find.text('Custom Range...'), findsOneWidget);

      // Tap Today
      await tester.tap(find.text('Today'));
      await pumpUi(tester);

      expect(find.text('Select Date Range'), findsNothing);
    });

    testWidgets('back button triggers onBack callback when provided', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var backTapped = false;
      await tester.pumpWidget(buildTestableWidget(
        onBack: () => backTapped = true,
      ));
      await pumpUi(tester);

      await tester.tap(find.byIcon(LucideIcons.chevronLeft));
      await pumpUi(tester);

      expect(backTapped, isTrue);
    });

    testWidgets('renders cleanly in dark mode without any errors', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget(brightness: Brightness.dark));
      await pumpUi(tester);

      expect(find.text('Trade Report'), findsOneWidget);
      expect(find.text('Closed Order Statistics'), findsOneWidget);
      expect(find.text('Equity Curve'), findsOneWidget);
      expect(find.text('P&L Analysis'), findsOneWidget);
    });
  });
}
