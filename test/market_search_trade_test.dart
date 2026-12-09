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
                      builder: (_) => const MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: '3503',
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

      // Verify account-linked trade controls are shown.
      expect(find.text('XAUUSD'), findsOneWidget);
      expect(find.text('TRADING ACCOUNT'), findsOneWidget);
      expect(find.text('Primary Standard · #3503'), findsOneWidget);
      expect(
        find.text('Account: 3503 · Order will be sent to MT5.'),
        findsOneWidget,
      );
      expect(find.text('VOLUME (LOTS)'), findsOneWidget);
      expect(find.text('SELL'), findsOneWidget);
      expect(find.text('BUY'), findsOneWidget);
      expect(find.text('Pending Order (Limit / Stop)'), findsOneWidget);

      // Switch to second live account and verify account updates.
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Raw ECN · #3508').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Account: 3508 · Order will be sent to MT5.'),
        findsOneWidget,
      );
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
                      builder: (_) => const MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: '3503',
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

      expect(find.text('Group: Standard'), findsOneWidget);
      final verticalListScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('MARKETS · STANDARD'),
        200,
        scrollable: verticalListScrollable,
      );
      expect(find.text('MARKETS · STANDARD'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2654.12 / 2654.42'),
        150,
        scrollable: verticalListScrollable,
      );
      expect(find.text('Gold Spot Standard'), findsOneWidget);
      expect(find.text('2654.12 / 2654.42'), findsOneWidget);

      // Switch to Cent account (#3508) and inject Cent group symbols & quote.
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#3508 · Cent').last);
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

      expect(find.text('Group: Cent'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('MARKETS · CENT'),
        200,
        scrollable: verticalListScrollable,
      );
      expect(find.text('MARKETS · CENT'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2655.00 / 2655.50'),
        150,
        scrollable: verticalListScrollable,
      );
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
      expect(find.text('2655.00'), findsNWidgets(2));
      expect(find.text('2655.50'), findsNWidgets(2));
      expect(find.text('0.50'), findsWidgets);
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

      // Quotes shortcut in Group bar navigates to Quotes page when tapped.
      expect(find.text('Quotes'), findsOneWidget);

      final verticalListScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('1.08425 / 1.08440'),
        150,
        scrollable: verticalListScrollable,
      );
      expect(find.text('1.08425 / 1.08440'), findsOneWidget);

      await tester.tap(find.text('Euro vs US Dollar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Live prices & spread from Quotes cache appear immediately without waiting.
      expect(find.text('MARKET PRICE · QUOTES'), findsOneWidget);
      expect(find.text('SELL (BID)'), findsOneWidget);
      expect(find.text('BUY (ASK)'), findsOneWidget);
      expect(find.text('0.00015'), findsOneWidget);
      expect(find.text('1.08425'), findsNWidgets(2));
      expect(find.text('1.08440'), findsNWidgets(2));

      // Verify Quotes Page shortcut inside trade sheet navigates to Quotes.
      await tester.tap(find.text('Quotes Page'));
      await tester.pumpAndSettle();
      expect(selectedPages, ['Quotes']);

      // Verify Quotes shortcut in Search Group bar also navigates to Quotes.
      await tester.tap(find.text('Open Search'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quotes'));
      await tester.pumpAndSettle();
      expect(selectedPages, ['Quotes', 'Quotes']);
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
                      builder: (_) => const MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: '3503',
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
      expect(find.text('0.022'), findsOneWidget);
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
                      builder: (_) => const MarketSearchBottomSheet(
                        accounts: accounts,
                        selectedAccountLogin: '3503',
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

      // Even before symbols_list arrives, live symbol_quote updates fallback Forex rows.
      await tester.tap(find.text('Forex'));
      await tester.pumpAndSettle();
      FlutterAppWebSocketService.instance.injectMessageForTesting({
        'type': 'symbol_quote',
        'symbol': 'EURUSD',
        'bid': 1.09111,
        'ask': 1.09126,
      });
      await tester.pumpAndSettle();
      final verticalListScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('1.09111 / 1.09126'),
        150,
        scrollable: verticalListScrollable,
      );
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
      expect(find.text('MARKETS · STANDARD'), findsOneWidget);
      expect(find.text('EURGBP'), findsOneWidget);
      expect(find.text('1.09111 / 1.09126'), findsOneWidget);
    },
  );
}
