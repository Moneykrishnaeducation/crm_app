import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/services/flutter_app_websocket_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpUi(WidgetTester tester) async {
  // Do not wait for repeating shimmer/pulse tickers to become idle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  const sampleAccounts = [
    BrokerAccount(
      'V Tamizharasan',
      '52132132',
      '1:500',
      '\$12,300.00',
      '\$12,450.00',
      'Live MT5',
    ),
    BrokerAccount(
      'XRSIM-USD-1',
      '3315',
      '1:500',
      '\$0.00',
      '\$0.00',
      'Live MT5',
    ),
  ];

  final sampleFunds = {
    '52132132': [
      const ActivityFundTransaction(
        id: 'tx-104',
        isDeposit: true,
        method: 'Internal Transfer',
        amount: 850.00,
        date: '2026-11-17 11:20',
        status: 'Completed',
        sourceLogin: '3315',
        destinationLogin: '52132132',
        tradingAccount: '52132132',
        isTransfer: true,
      ),
      const ActivityFundTransaction(
        id: 'tx-101',
        isDeposit: true,
        method: 'Bank Transfer',
        amount: 5000.00,
        date: '2026-11-16 14:20',
        status: 'Completed',
        tradingAccount: '52132132',
      ),
      const ActivityFundTransaction(
        id: 'tx-102',
        isDeposit: false,
        method: 'USDT TRC20',
        amount: 1200.00,
        date: '2026-11-15 11:35',
        status: 'Completed',
        tradingAccount: '52132132',
      ),
      const ActivityFundTransaction(
        id: 'tx-105',
        isDeposit: true,
        method: 'Crypto Deposit',
        amount: 300.00,
        date: '2026-11-18 09:00',
        status: 'Pending',
        tradingAccount: '52132132',
      ),
    ],
    '3315': [
      const ActivityFundTransaction(
        id: 'tx-301',
        isDeposit: false,
        method: 'Internal Transfer',
        amount: 850.00,
        date: '2026-11-17 11:20',
        status: 'Completed',
        sourceLogin: '3315',
        destinationLogin: '52132132',
        tradingAccount: '3315',
        isTransfer: true,
      ),
    ],
  };

  Widget buildTestableWidget({
    List<BrokerAccount>? accounts = sampleAccounts,
    String? selectedAccountLogin,
    ValueChanged<String>? onAccountChanged,
    Map<String, List<ActivityFundTransaction>>? externalFundTransactions,
    Map<String, List<ActivityOpenPosition>>? externalOpenPositions,
    Map<String, List<ActivityClosedPosition>>? externalClosedPositions,
    Brightness brightness = Brightness.light,
  }) {
    return MaterialApp(
      scaffoldMessengerKey: appScaffoldMessengerKey,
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
      home: Scaffold(
        body: BrokerTransactionsPage(
          accounts: accounts,
          selectedAccountLogin: selectedAccountLogin,
          onAccountChanged: onAccountChanged,
          externalFundTransactions: externalFundTransactions,
          externalOpenPositions: externalOpenPositions,
          externalClosedPositions: externalClosedPositions,
        ),
      ),
    );
  }

  group('BrokerTransactionsPage Activity & Orders Workspace Tests', () {
    testWidgets('renders account selector bar, hero card, 4 tabs, and No Data without fallback', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await _pumpUi(tester);

      // Verify Account Selector Bar top header icons are NOT present
      expect(find.byIcon(LucideIcons.bell), findsNothing);
      expect(find.byIcon(LucideIcons.headset), findsNothing);
      expect(find.text('99+'), findsNothing);

      // Verify Account Selector Chip inside Hero Equity & Balance Card
      expect(find.text('V Tamizharasan'), findsOneWidget);
      expect(find.text('52132132'), findsOneWidget);

      // Verify Hero Equity & Balance Card
      expect(find.text('TOTAL EQUITY'), findsOneWidget);
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('OPEN P&L'), findsOneWidget);
      expect(find.text('BALANCE'), findsOneWidget);
      expect(find.textContaining('USD'), findsWidgets);

      // Verify 4 Tabs
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Funds'), findsOneWidget);

      // Verify Authentic "No Data" with custom painter
      expect(find.text('No Data'), findsOneWidget);
    });

    testWidgets(
      'active tab colors follow the light and dark theme palettes',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            buildTestableWidget(accounts: const [], brightness: brightness),
          );
          await _pumpUi(tester);
          await tester.tap(find.text('Closed'));
          await _pumpUi(tester);

          final scheme = ThemeData(
            brightness: brightness,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1658C9),
              brightness: brightness,
            ),
          ).colorScheme;
          final activeTabMaterial = find
              .ancestor(
                of: find.text('Closed'),
                matching: find.byType(Material),
              )
              .first;

          expect(
            tester.widget<Material>(activeTabMaterial).color,
            scheme.primaryContainer,
          );
          expect(
            tester.widget<Text>(find.text('Closed')).style?.color,
            scheme.onPrimaryContainer,
          );
          expect(
            tester.widget<Icon>(find.byIcon(LucideIcons.history)).color,
            scheme.onPrimaryContainer,
          );
        }
      },
    );

    testWidgets('toggles eye icon to obscure equity and balance', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await _pumpUi(tester);

      // Initially eye is open
      expect(find.byIcon(LucideIcons.eye), findsOneWidget);
      expect(find.text('•••••••• USD'), findsNothing);

      // Tap eye toggle
      await tester.tap(find.byIcon(LucideIcons.eye));
      await _pumpUi(tester);

      // Obscured state
      expect(find.byIcon(LucideIcons.eyeOff), findsOneWidget);
      expect(find.text('•••••••• USD'), findsOneWidget);
      expect(find.text('••••••'), findsNWidgets(2)); // P&L and Balance

      // Tap eye again to unmask
      await tester.tap(find.byIcon(LucideIcons.eyeOff));
      await _pumpUi(tester);

      expect(find.byIcon(LucideIcons.eye), findsOneWidget);
      expect(find.text('•••••••• USD'), findsNothing);
    });

    testWidgets('tapping Trade Report navigates to TradeReportPage and can pop back', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget());
      await _pumpUi(tester);

      // Tap Trade Report
      await tester.tap(find.text('Report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(TradeReportPage), findsOneWidget);
      expect(find.text('Trade Time'), findsOneWidget);
      expect(find.text('Closed Order Statistics'), findsOneWidget);
      expect(find.text('Order P&L (USD)'), findsOneWidget);
      expect(find.text('Total P&L (USD)'), findsOneWidget);
      expect(find.text('Equity Curve'), findsOneWidget);
      expect(find.text('P&L Analysis'), findsOneWidget);

      // Pop back via Chevron Left
      await tester.ensureVisible(find.byIcon(LucideIcons.chevronLeft));
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.chevronLeft));
      await _pumpUi(tester);

      expect(find.byType(TradeReportPage), findsNothing);
      expect(find.text('52132132'), findsOneWidget);
    });

    testWidgets('switching account updates selected account and zero balance for 3315', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? changedLogin;
      await tester.pumpWidget(
        buildTestableWidget(
          onAccountChanged: (login) => changedLogin = login,
        ),
      );
      await _pumpUi(tester);

      // Tap account selector
      await tester.tap(find.text('V Tamizharasan'));
      await _pumpUi(tester);

      expect(find.text('Trading Accounts'), findsOneWidget);
      expect(find.text('XRSIM-USD-1'), findsOneWidget);
      expect(
        tester.getSize(find.byType(BottomSheet).last).height,
        lessThan(tester.view.physicalSize.height * 0.88),
      );

      // Tap account 3315
      await tester.ensureVisible(find.text('XRSIM-USD-1'));
      await tester.pump();
      await tester.tap(find.text('XRSIM-USD-1'));
      await _pumpUi(tester);

      expect(changedLogin, equals('3315'));
      expect(find.text('3315'), findsOneWidget);
      expect(find.text('0.00 USD'), findsOneWidget);
      expect(find.text('0.00'), findsNWidgets(2)); // P&L and Balance
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('No Data'), findsOneWidget);
    });

    testWidgets('Funds tab replaces All with Pending and displays selected trading account details only', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestableWidget(
          externalFundTransactions: sampleFunds,
        ),
      );
      await _pumpUi(tester);

      // Switch to Funds Tab
      await tester.tap(find.text('Funds'));
      await _pumpUi(tester);

      // Verify 'All' filter chip is REMOVED and replaced with 'Pending'
      expect(find.text('All'), findsNothing);
      expect(find.widgetWithText(AnimatedContainer, 'Pending'), findsNWidgets(2));
      expect(find.widgetWithText(AnimatedContainer, 'Deposits'), findsOneWidget);
      expect(find.widgetWithText(AnimatedContainer, 'Withdrawals'), findsOneWidget);
      expect(find.widgetWithText(AnimatedContainer, 'Transfers'), findsOneWidget);

      // Under 'Pending' filter (active by default), only pending transactions for selected account (52132132) show
      expect(find.textContaining('Crypto Deposit'), findsOneWidget);
      expect(find.text('+\$300.00'), findsOneWidget);
      expect(find.textContaining('Bank Transfer'), findsNothing);

      // Filter to Deposits
      await tester.tap(find.widgetWithText(AnimatedContainer, 'Deposits'));
      await _pumpUi(tester);

      expect(find.textContaining('Bank Transfer'), findsOneWidget);
      expect(find.text('+\$5000.00'), findsOneWidget);
      expect(find.textContaining('USDT TRC20'), findsNothing);

      // Filter to Withdrawals
      await tester.tap(find.widgetWithText(AnimatedContainer, 'Withdrawals'));
      await _pumpUi(tester);

      expect(find.textContaining('USDT TRC20'), findsOneWidget);
      expect(find.text('-\$1200.00'), findsOneWidget);
      expect(find.textContaining('Bank Transfer'), findsNothing);

      // Filter to Transfers
      await tester.tap(find.widgetWithText(AnimatedContainer, 'Transfers'));
      await _pumpUi(tester);

      expect(find.text('Transfer In'), findsOneWidget);
      expect(find.text('INTERNAL'), findsOneWidget);
      expect(find.text('+\$850.00'), findsOneWidget);
      expect(find.textContaining('From #3315'), findsOneWidget);
    });

    testWidgets('partial deposits show the received and requested amounts', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final partialFunds = {
        '52132132': const [
          ActivityFundTransaction(
            id: 'tx-partial',
            isDeposit: true,
            method: 'Deposit Trading',
            amount: 10,
            receivedAmount: 1,
            requestedAmount: 10,
            isPartial: true,
            date: '2026-11-26T13:12:27',
            status: 'Approved',
            tradingAccount: '52132132',
          ),
        ],
      };
      await tester.pumpWidget(
        buildTestableWidget(externalFundTransactions: partialFunds),
      );
      await _pumpUi(tester);
      await tester.tap(find.text('Funds'));
      await _pumpUi(tester);
      await tester.tap(find.widgetWithText(AnimatedContainer, 'Deposits'));
      await _pumpUi(tester);

      expect(find.text('PARTIAL'), findsOneWidget);
      expect(find.text('+\$1.00'), findsOneWidget);
      expect(find.text('Req: \$10.00'), findsOneWidget);
      expect(find.textContaining('Nov 26, 2026'), findsOneWidget);
      expect(find.textContaining('T13:12'), findsNothing);
    });

    test('partial received amount parses from admin comment', () {
      expect(
        parsePartialReceivedAmount({
          'partially_paid': 1,
          'amountUSD': 10,
          'adminComment':
              r'Partially paid: Received $1.00 of requested $10.00',
        }),
        1,
      );
    });

    testWidgets('Funds tab only shows selected account transactions when switched', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestableWidget(
          externalFundTransactions: sampleFunds,
        ),
      );
      await _pumpUi(tester);

      // Switch account to 3315
      await tester.tap(find.text('V Tamizharasan'));
      await _pumpUi(tester);
      await tester.ensureVisible(find.text('XRSIM-USD-1'));
      await tester.pump();
      await tester.tap(find.text('XRSIM-USD-1'));
      await _pumpUi(tester);

      // Switch to Funds Tab
      await tester.tap(find.text('Funds'));
      await _pumpUi(tester);

      // For account 3315, pending has no transactions -> shows No Data
      expect(find.text('No Data'), findsOneWidget);

      // Filter to Transfers for account 3315
      await tester.tap(find.text('Transfers'));
      await _pumpUi(tester);

      // Only 3315's Transfer Out shows, 52132132's Bank Transfer does not show
      expect(find.text('Transfer Out'), findsOneWidget);
      expect(find.text('-\$850.00'), findsOneWidget);
      expect(find.text('+\$5000.00'), findsNothing);
    });

    testWidgets('Funds search filters by transaction ID and clear restores results', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestableWidget(externalFundTransactions: sampleFunds),
      );
      await _pumpUi(tester);

      await tester.tap(find.text('Funds'));
      await _pumpUi(tester);

      expect(find.textContaining('Crypto Deposit'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'tx-105');
      await _pumpUi(tester);
      expect(find.textContaining('Crypto Deposit'), findsOneWidget);
      expect(find.textContaining('Bank Transfer'), findsNothing);

      await tester.enterText(find.byType(TextField), 'not-a-real-transaction');
      await _pumpUi(tester);
      expect(find.text('No Data'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await _pumpUi(tester);
      expect(find.textContaining('Crypto Deposit'), findsOneWidget);
    });

    testWidgets('Funds search is case-insensitive for transaction methods', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestableWidget(externalFundTransactions: sampleFunds),
      );
      await _pumpUi(tester);

      await tester.tap(find.text('Funds'));
      await _pumpUi(tester);
      await tester.enterText(find.byType(TextField), 'CRYPTO');
      await _pumpUi(tester);

      expect(find.textContaining('Crypto Deposit'), findsOneWidget);
      expect(find.text('No Data'), findsNothing);
    });

    testWidgets('renders cleanly in dark mode without any errors', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestableWidget(brightness: Brightness.dark));
      await _pumpUi(tester);

      expect(find.text('V Tamizharasan'), findsOneWidget);
      expect(find.text('TOTAL EQUITY'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('No Data'), findsOneWidget);
    });

    testWidgets('closed positions tolerate null stop-loss and take-profit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestableWidget(
          externalClosedPositions: {
            '52132132': [
              const ActivityClosedPosition(
                id: 'closed-null-levels',
                symbol: 'EURUSD',
                isBuy: true,
                lots: 0.1,
                openPrice: 1.1,
                closePrice: 1.2,
                netProfit: 10,
                closeTime: '2026-12-12 09:00:00',
                sl: null,
                tp: null,
              ),
            ],
          },
        ),
      );
      await _pumpUi(tester);

      await tester.tap(find.text('Closed'));
      await _pumpUi(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Closed trade details removes Is Cent, Contract Size, Effective Volume and orders MT5 fields correctly',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sampleClosed = {
          '52132132': [
            const ActivityClosedPosition(
              id: '824104254',
              symbol: 'ETHUSD.r',
              isBuy: true,
              lots: 0.1,
              openPrice: 1464.69,
              closePrice: 1460.04,
              netProfit: -0.47,
              closeTime: '2026.12.12 09:20:39',
              rawData: {
                'ticket': 824104254,
                'symbol': 'ETHUSD.r',
                'type': 'buy',
                'volume': 0.1,
                'open_price': 1464.69,
                'close_price': 1460.04,
                'profit': -0.47,
                'close_time': '2026.12.12 09:20:39',
                'contract_size': 1.0,
                'effective_volume': 0.1,
                'open_time': '2026.12.12 09:17:42',
                'commission': -0.4,
                'swap': 0.0,
                'sl': '',
                'tp': '',
                'is_cent': false,
              },
            ),
          ],
        };

        await tester.pumpWidget(
          buildTestableWidget(externalClosedPositions: sampleClosed),
        );
        await _pumpUi(tester);

        await tester.tap(find.text('Closed'));
        await _pumpUi(tester);

        await tester.tap(find.byTooltip('View complete MT5 trade details'));
        await _pumpUi(tester);

        expect(find.text('Closed trade details'), findsOneWidget);
        expect(find.text('13 fields'), findsOneWidget);
        expect(find.text('Is Cent'), findsNothing);
        expect(find.text('Contract Size'), findsNothing);
        expect(find.text('Effective Volume'), findsNothing);

        const expectedOrder = [
          'Open Time',
          'Ticket',
          'Order Type',
          'Volume',
          'Symbol',
          'Open Price',
          'SL',
          'TP',
          'Close Time',
          'Close Price',
          'Commission',
          'Swap',
          'Net Profit',
        ];

        final sheetFinder = find.byType(DraggableScrollableSheet);
        double previousY = -1;
        for (final label in expectedOrder) {
          final labelFinder = find.descendant(
            of: sheetFinder,
            matching: find.text(label),
          );
          expect(labelFinder, findsOneWidget, reason: 'Missing field: $label');
          final currentY = tester.getTopLeft(labelFinder).dy;
          expect(
            currentY,
            greaterThan(previousY),
            reason: 'Expected "$label" to appear below previous field',
          );
          previousY = currentY;
        }
      },
    );

    testWidgets(
      'Open position and closed trade cards show SL and TP values when present',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sampleOpen = {
          '52132132': [
            const ActivityOpenPosition(
              id: '7001',
              symbol: 'XAUUSD',
              isBuy: true,
              lots: 0.25,
              openPrice: 2650.5,
              currentPrice: 2658.2,
              profit: 192.5,
              sl: 2640.0,
              tp: 2680.0,
              openTime: '2026.12.12 09:00:00',
            ),
          ],
        };

        final sampleClosed = {
          '52132132': [
            const ActivityClosedPosition(
              id: '824104255',
              symbol: 'ETHUSD.r',
              isBuy: true,
              lots: 0.1,
              openPrice: 1464.69,
              closePrice: 1472.00,
              netProfit: 0.73,
              closeTime: '2026.12.12 09:20:39',
              sl: 1450.0,
              tp: 1480.0,
              rawData: {
                'ticket': 824104255,
                'symbol': 'ETHUSD.r',
                'type': 'buy',
                'volume': 0.1,
                'open_price': 1464.69,
                'close_price': 1472.00,
                'profit': 0.73,
                'close_time': '2026.12.12 09:20:39',
                'open_time': '2026.12.12 09:17:42',
                'commission': -0.4,
                'swap': 0.0,
                'stop_loss': 1450.0,
                'take_profit': 1480.0,
              },
            ),
          ],
        };

        await tester.pumpWidget(
          buildTestableWidget(
            externalOpenPositions: sampleOpen,
            externalClosedPositions: sampleClosed,
          ),
        );
        await _pumpUi(tester);

        // Open tab shows SL and TP on the card without requiring expansion.
        expect(find.text('Stop Loss'), findsOneWidget);
        expect(find.text('2640.0'), findsOneWidget);
        expect(find.text('Take Profit'), findsOneWidget);
        expect(find.text('2680.0'), findsOneWidget);

        await tester.ensureVisible(find.text('Close position'));
        await tester.tap(find.text('Close position'));
        await _pumpUi(tester);
        expect(find.text('Close Position'), findsOneWidget);
        expect(
          tester.getSize(find.byType(BottomSheet).last).height,
          lessThan(tester.view.physicalSize.height * 0.88),
        );
        await tester.tap(find.text('Keep Position'));
        await _pumpUi(tester);

        // Closed tab shows SL and TP on the card and inside Closed trade details.
        await tester.tap(find.text('Closed'));
        await _pumpUi(tester);

        expect(find.text('Stop Loss'), findsOneWidget);
        expect(find.text('1450.0'), findsOneWidget);
        expect(find.text('Take Profit'), findsOneWidget);
        expect(find.text('1480.0'), findsOneWidget);

        await tester.tap(find.byTooltip('View complete MT5 trade details'));
        await _pumpUi(tester);

        final sheetFinder = find.byType(DraggableScrollableSheet);
        expect(
          find.descendant(of: sheetFinder, matching: find.text('SL')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('1450.0')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('TP')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('1480.0')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Stop Loss')),
          findsNothing,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Take Profit')),
          findsNothing,
        );
      },
    );
  });

  group('Live open position SL/TP sync & modification', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      await AuthApi.instance.resetForTesting();
      AppNotificationCenter.instance.resetToDefault();
      FlutterAppWebSocketService.instance.requestHandlerForTesting = null;
    });

    tearDown(() async {
      FlutterAppWebSocketService.instance.requestHandlerForTesting = null;
      AppNotificationCenter.instance.resetToDefault();
      await AuthApi.instance.resetForTesting();
    });

    Widget buildLiveActivityWidget() {
      return MaterialApp(
        scaffoldMessengerKey: appScaffoldMessengerKey,
        home: const Scaffold(
          body: BrokerTransactionsPage(
            isActive: true,
            accounts: [
              BrokerAccount(
                'V Tamizharasan',
                '52132132',
                '1:500',
                '\$897.63',
                '\$897.58',
                'Live MT5',
              ),
            ],
            selectedAccountLogin: '52132132',
          ),
        ),
      );
    }

    testWidgets(
      'loads SL/TP from open_positions_request even when live monitor sends 0 and preserves after modify',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
        var serverSl = 47200.0;
        var serverTp = 48200.0;
        var returnStaleZeroAfterModify = false;
        var modifyCallCount = 0;

        AuthApi.instance.setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.endsWith('modify-position/52132132/')) {
              modifyCallCount++;
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              serverSl = (body['stop_loss'] as num).toDouble();
              serverTp = (body['take_profit'] as num).toDouble();
              returnStaleZeroAfterModify = true;
              return http.Response(
                jsonEncode(<String, dynamic>{
                  'success': true,
                  'message': 'S/L and T/P updated on MT5.',
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode(<String, dynamic>{'success': true}),
              200,
            );
          }),
        );

        var openPositionsCallCount = 0;
        FlutterAppWebSocketService.instance.requestHandlerForTesting =
            (payload) async {
              if (payload['type'] == 'open_positions_request') {
                openPositionsCallCount++;
                final sl = returnStaleZeroAfterModify ? 0.0 : serverSl;
                final tp = returnStaleZeroAfterModify ? 0.0 : serverTp;
                returnStaleZeroAfterModify = false;
                return <String, dynamic>{
                  'type': 'open_positions_response',
                  'success': true,
                  'positions': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'ticket': 9001,
                      'symbol': 'BTCUSD.r',
                      'type': 'BUY',
                      'volume': 0.01,
                      'open_price': 47677.66,
                      'current_price': 47672.33,
                      'profit': -0.05,
                      'SL': sl,
                      'TP': tp,
                      'open_time': '2026-12-12T10:27:00Z',
                    },
                  ],
                };
              }
              return <String, dynamic>{'success': true};
            };

        AppNotificationCenter.instance.setPortfolioAccountsForTesting(
          <Map<String, dynamic>>[
            <String, dynamic>{'accountId': '52132132', 'isDemo': false},
          ],
        );
        // Live monitor snapshot initially carries placeholder 0s for SL/TP.
        AppNotificationCenter.instance.handleMonitorFrameForTesting(
          <String, dynamic>{
            'type': 'open_positions_update',
            'positions': <Map<String, dynamic>>[
              <String, dynamic>{
                '_accountId': '52132132',
                'ticket': 9001,
                'symbol': 'BTCUSD.r',
                'type': 'BUY',
                'volume': 0.01,
                'open_price': 47677.66,
                'current_price': 47672.33,
                'profit': -0.05,
                'sl': 0,
                'tp': 0,
              },
            ],
          },
        );

        await tester.pumpWidget(buildLiveActivityWidget());
        await _pumpUi(tester);

        expect(openPositionsCallCount, greaterThanOrEqualTo(1));
        expect(find.text('47200.0'), findsOneWidget);
        expect(find.text('48200.0'), findsOneWidget);

        // Subsequent live monitor update with placeholder 0s must not wipe SL/TP.
        AppNotificationCenter.instance.handleMonitorFrameForTesting(
          <String, dynamic>{
            'type': 'open_positions_update',
            'positions': <Map<String, dynamic>>[
              <String, dynamic>{
                '_accountId': '52132132',
                'ticket': 9001,
                'symbol': 'BTCUSD.r',
                'type': 'BUY',
                'volume': 0.01,
                'open_price': 47677.66,
                'current_price': 47680.0,
                'profit': 0.02,
                'sl': 0,
                'tp': 0,
              },
            ],
          },
        );
        await tester.pump();
        expect(find.text('47200.0'), findsOneWidget);
        expect(find.text('48200.0'), findsOneWidget);

        // Modify S/L and T/P via the bottom sheet.
        await tester.tap(find.text('Modify S/L · T/P'));
        await _pumpUi(tester);

        await tester.enterText(
          find.widgetWithText(TextField, 'Stop Loss (S/L)'),
          '47500',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Take Profit (T/P)'),
          '48500',
        );
        await tester.tap(find.text('Update'));
        for (var i = 0; i < 40 && modifyCallCount < 1; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump();
        }
        expect(modifyCallCount, 1);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await _pumpUi(tester);

        // Even though the first open_positions_response returned stale 0s,
        // the modified SL and TP remain visible.
        expect(find.text('47500.0'), findsOneWidget);
        expect(find.text('48500.0'), findsOneWidget);

        // Subsequent live monitor frame omitting SL/TP also preserves them.
        AppNotificationCenter.instance.handleMonitorFrameForTesting(
          <String, dynamic>{
            'type': 'open_positions_update',
            'positions': <Map<String, dynamic>>[
              <String, dynamic>{
                '_accountId': '52132132',
                'ticket': 9001,
                'symbol': 'BTCUSD.r',
                'type': 'BUY',
                'volume': 0.01,
                'open_price': 47677.66,
                'current_price': 47690.0,
                'profit': 0.12,
              },
            ],
          },
        );
        await tester.pump();
        expect(find.text('47500.0'), findsOneWidget);
        expect(find.text('48500.0'), findsOneWidget);

        // Allow scheduled 1.5s delayed resync timer to settle cleanly.
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('47500.0'), findsOneWidget);
        expect(find.text('48500.0'), findsOneWidget);

        // Explicitly removing SL and TP (setting 0) updates the display back to —.
        await tester.tap(find.text('Modify S/L · T/P'));
        await _pumpUi(tester);
        await tester.enterText(
          find.widgetWithText(TextField, 'Stop Loss (S/L)'),
          '0',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Take Profit (T/P)'),
          '0',
        );
        await tester.tap(find.text('Update'));
        for (var i = 0; i < 40 && modifyCallCount < 2; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump();
        }
        expect(modifyCallCount, 2);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await _pumpUi(tester);
        expect(find.text('47500.0'), findsNothing);
        expect(find.text('48500.0'), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('47500.0'), findsNothing);
        expect(find.text('48500.0'), findsNothing);
      },
    );
  });
}
