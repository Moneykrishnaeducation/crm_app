import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/services/flutter_app_websocket_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
  });

  tearDown(() async {
    FlutterAppWebSocketService.instance.clearCachedQuotesForTesting();
    await AuthApi.instance.resetForTesting();
  });

  testWidgets(
    'tapping a searched market opens account-linked trade placement instead of placeholder UI',
    (tester) async {
      const accounts = <BrokerAccount>[
        BrokerAccount(
          'Primary Standard',
          '3503',
          '1:500',
          r'$1,250.00',
          r'$1,250.00',
          'Live MT5',
          groupAlias: 'Standard',
          isPrimary: true,
        ),
        BrokerAccount(
          'Raw ECN',
          '3508',
          '1:200',
          r'$4,800.00',
          r'$4,800.00',
          'Live MT5',
          groupAlias: 'Raw',
        ),
      ];

      String selectedLogin = '3503';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: selectedLogin,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();

      // Search for XAUUSD to reveal the market item.
      await tester.enterText(find.byType(TextField), 'XAUUSD');
      await tester.pumpAndSettle();
      expect(find.text('Gold vs US Dollar'), findsOneWidget);

      await tester.tap(find.text('Gold vs US Dollar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Verify placeholder UI from old implementation is completely gone.
      expect(
        find.text(
          'Live quotes and symbol-specific trade controls are not connected to this search yet.',
        ),
        findsNothing,
      );
      expect(find.text('Open Trading Accounts'), findsNothing);

      // Verify account-linked trade controls are shown without trading account list or spread.
      expect(find.text('XAUUSD'), findsOneWidget);
      expect(find.text('TRADING ACCOUNT'), findsNothing);
      expect(find.text('Primary Standard · #3503'), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('SPREAD'), findsNothing);
      expect(
        find.text('Account: 3503 · Order will be sent to MT5.'),
        findsOneWidget,
      );
      expect(find.text('VOLUME (LOTS)'), findsOneWidget);
      expect(find.text('S/L price (optional)'), findsOneWidget);
      expect(find.text('T/P price (optional)'), findsOneWidget);
      final volumeField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Custom volume (lots)',
      );
      expect(
        tester.widget<TextField>(volumeField).controller?.text,
        '0.01',
      );
      expect(find.text('SELL'), findsOneWidget);
      expect(find.text('BUY'), findsOneWidget);
      expect(find.text('Pending Order (Limit / Stop)'), findsOneWidget);
    },
  );

  testWidgets(
    'shows open trading accounts fallback only when user has no live accounts',
    (tester) async {
      final selectedPages = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: const <BrokerAccount>[],
                        onSelectPage: selectedPages.add,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'XAUUSD');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gold vs US Dollar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.text(
          'Live quotes and symbol-specific trade controls are not connected to this search yet.',
        ),
        findsNothing,
      );
      expect(
        find.textContaining('No live trading account available.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Open Trading Accounts'));
      await tester.pumpAndSettle();
      expect(selectedPages, ['Trading Accounts']);
    },
  );

  testWidgets(
    'loads group-specific symbols and quotes per account and carries them into trade sheet',
    (tester) async {
      const accounts = <BrokerAccount>[
        BrokerAccount(
          'Standard Account',
          '3503',
          '1:500',
          r'$1,250.00',
          r'$1,250.00',
          'Live MT5',
          groupAlias: 'Standard',
          isPrimary: true,
        ),
        BrokerAccount(
          'Cent Account',
          '3508',
          '1:1000',
          r'$500.00',
          r'$500.00',
          'Live MT5',
          groupAlias: 'Cent',
        ),
      ];

      String selectedLogin = '3503';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: selectedLogin,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();

      // Inject Standard group symbols & live quote for account #3503.
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbols_list',
        'account_id': '3503',
        'group_alias': 'Standard',
        'symbols': [
          {
            'symbol': 'XAUUSD',
            'category': 'commodities',
            'description': 'Gold Spot Standard',
            'digits': 2,
          },
        ],
      });
      await tester.pump();
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbol_quote',
        'account_id': '3503',
        'symbol': 'XAUUSD',
        'bid': 2654.12,
        'ask': 2654.42,
      });
      await tester.pumpAndSettle();

      expect(find.text('Group: Standard'), findsNothing);
      expect(find.text('Quotes'), findsNothing);
      expect(find.text('Account'), findsNothing);
      // On All with empty query, only Suggested Destinations show (no markets below).
      expect(find.text('SUGGESTED DESTINATIONS'), findsOneWidget);
      expect(find.text('MARKETS · STANDARD'), findsNothing);
      expect(find.text('2654.12 / 2654.42'), findsNothing);

      // Selecting a market category chip shows only that category's markets.
      await tester.tap(find.text('Metals'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTED DESTINATIONS'), findsNothing);
      expect(find.text('MARKETS · STANDARD'), findsOneWidget);
      expect(find.text('Gold Spot Standard'), findsOneWidget);
      expect(find.text('2654.12 / 2654.42'), findsOneWidget);

      // Switch active account to Cent (#3508), reopen Search, and verify Cent symbols & quote.
      Navigator.of(tester.element(find.text('MARKETS · STANDARD'))).pop();
      await tester.pumpAndSettle();
      selectedLogin = '3508';
      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();

      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbols_list',
        'account_id': '3508',
        'group_alias': 'Cent',
        'symbols': [
          {
            'symbol': 'XAUUSDc',
            'category': 'commodities',
            'description': 'Gold Spot Cent',
            'digits': 2,
          },
        ],
      });
      await tester.pump();
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbol_quote',
        'account_id': '3508',
        'symbol': 'XAUUSDc',
        'bid': 2655.00,
        'ask': 2655.50,
      });
      await tester.pumpAndSettle();

      await tester.tap(find.text('Metals'));
      await tester.pumpAndSettle();

      expect(find.text('Group: Cent'), findsNothing);
      expect(find.text('Account'), findsNothing);
      expect(find.text('SUGGESTED DESTINATIONS'), findsNothing);
      expect(find.text('MARKETS · CENT'), findsOneWidget);
      expect(find.text('Gold Spot Cent'), findsOneWidget);
      expect(find.text('2655.00 / 2655.50'), findsOneWidget);

      // Tap XAUUSDc and verify trade placement opens with Cent symbol, account, and prices.
      await tester.ensureVisible(find.text('Gold Spot Cent'));
      await tester.tap(find.text('Gold Spot Cent'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('XAUUSDc'), findsOneWidget);
      expect(
        find.text('Account: 3508 · Order will be sent to MT5.'),
        findsOneWidget,
      );
      expect(find.text('MARKET PRICE · QUOTES'), findsOneWidget);
      expect(find.text('SPREAD'), findsNothing);
      expect(find.text('2655.00'), findsNWidgets(2));
      expect(find.text('2655.50'), findsNWidgets(2));
      expect(find.text('0.50'), findsOneWidget);
    },
  );

  testWidgets(
    'immediately shows pre-cached Quotes symbols and live prices when search opens',
    (tester) async {
      final selectedPages = <String>[];
      const accounts = <BrokerAccount>[
        BrokerAccount(
          'Standard Account',
          '3503',
          '1:500',
          r'$1,250.00',
          r'$1,250.00',
          'Live MT5',
          groupAlias: 'Standard',
          isPrimary: true,
        ),
      ];

      // Simulate QuotesPage / Dashboard having already received group symbols & quote
      // (including string bid/ask and omitted account_id on symbol_quote).
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbols_list',
        'account_id': '3503',
        'group_alias': 'Standard',
        'symbols': [
          {
            'symbol': 'EURUSD',
            'category': 'forex',
            'description': 'Euro vs US Dollar',
            'digits': 5,
          },
        ],
      });
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbol_quote',
        'symbol': 'EURUSD',
        'bid': '1.08425',
        'ask': '1.08440',
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: '3503',
                        onSelectPage: selectedPages.add,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();

      // Group, Account, and Quotes bar are all removed from the Search sheet.
      expect(find.text('Quotes'), findsNothing);
      expect(find.text('Account'), findsNothing);

      await tester.tap(find.text('Forex'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTED DESTINATIONS'), findsNothing);
      expect(find.text('1.08425 / 1.08440'), findsOneWidget);

      await tester.tap(find.text('Euro vs US Dollar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Live prices from Quotes cache appear immediately without spread or account selector.
      expect(find.text('MARKET PRICE · QUOTES'), findsOneWidget);
      expect(find.text('SELL (BID)'), findsOneWidget);
      expect(find.text('BUY (ASK)'), findsOneWidget);
      expect(find.text('SPREAD'), findsNothing);
      expect(find.text('0.00015'), findsNothing);
      expect(find.text('1.08425'), findsNWidgets(2));
      expect(find.text('1.08440'), findsNWidgets(2));

      // Verify Quotes Page shortcut inside trade sheet navigates to Quotes.
      await tester.tap(find.text('Quotes Page'));
      await tester.pumpAndSettle();
      expect(selectedPages, ['Quotes']);
    },
  );

  testWidgets(
    'hydrates market prices directly from QuotesPage snapshot including 3-digit JPY quotes',
    (tester) async {
      const accounts = <BrokerAccount>[
        BrokerAccount(
          'Standard Account',
          '3503',
          '1:500',
          r'$1,250.00',
          r'$1,250.00',
          'Live MT5',
          groupAlias: 'Standard',
          isPrimary: true,
        ),
      ];

      FlutterAppWebSocketService.instance.recordQuotesPageSnapshot(
        accountLogin: '3503',
        entries: const [
          CachedQuoteEntry(
            symbol: 'USDJPY',
            category: 'Forex',
            digits: 3,
            accountLogin: '3503',
            groupAlias: 'Standard',
            sellPrice: 150.123,
            buyPrice: 150.145,
            sellDisplay: '150.123',
            buyDisplay: '150.145',
            hasLiveQuote: true,
          ),
        ],
      );

      String selectedLogin = '3503';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: selectedLogin,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'USDJPY');
      await tester.pumpAndSettle();

      expect(find.text('150.123 / 150.145'), findsOneWidget);
      expect(find.text('US Dollar vs Japanese Yen'), findsOneWidget);
      expect(find.text('Forex'), findsWidgets);
      await tester.tap(find.text('150.123 / 150.145'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('150.123'), findsNWidgets(2));
      expect(find.text('150.145'), findsNWidgets(2));
      expect(find.text('SPREAD'), findsNothing);
      expect(find.text('0.022'), findsNothing);
    },
  );

  testWidgets(
    'accepts Dashboard/Quotes symbols_list with any request_id for matching account and live quotes without symbols_list',
    (tester) async {
      const accounts = <BrokerAccount>[
        BrokerAccount(
          'Standard Account',
          '3503',
          '1:500',
          r'$1,250.00',
          r'$1,250.00',
          'Live MT5',
          groupAlias: 'Standard',
          isPrimary: true,
        ),
      ];

      String selectedLogin = '3503';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: selectedLogin,
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Top 8'), findsOneWidget);

      // Even before symbols_list arrives, live symbol_quote updates fallback Forex rows
      // and market filter tabs do not show Suggested Destinations below.
      await tester.tap(find.text('Forex'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTED DESTINATIONS'), findsNothing);
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbol_quote',
        'symbol': 'EURUSD',
        'bid': 1.09111,
        'ask': 1.09126,
      });
      await tester.pumpAndSettle();
      expect(find.text('1.09111 / 1.09126'), findsOneWidget);

      // Dashboard/QuotesPage symbols_list with request_id: 1 for same account is accepted.
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbols_list',
        'account_id': '3503',
        'request_id': 1,
        'group_alias': 'Standard',
        'symbols': [
          {'symbol': 'EURUSD', 'category': 'forex', 'digits': 5},
          {'symbol': 'EURGBP', 'category': 'forex', 'digits': 5},
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTED DESTINATIONS'), findsNothing);
      expect(find.text('MARKETS · STANDARD'), findsOneWidget);
      expect(find.text('EURGBP'), findsOneWidget);
      expect(find.text('1.09111 / 1.09126'), findsOneWidget);

      // Switching back to All keeps all Top 8 Suggested Destinations intact and hides markets.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('Top 8'), findsOneWidget);
      expect(find.text('MARKETS · STANDARD'), findsNothing);
      expect(find.text('1.09111 / 1.09126'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Demo Accounts'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Demo Accounts'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Internal Transfer'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Internal Transfer'), findsOneWidget);
    },
  );
}
