import 'dart:convert';

import 'package:crm_app/pages/funds_action_dialog.dart';
import 'package:crm_app/pages/mam/mam_page.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_master_card.dart';
import 'package:crm_app/pages/mam/widgets/mam_master_node_workspace.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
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
    AuthApi.instance.setSessionForTesting(
      accessToken: 'test-token',
      cookies: <String, String>{'client_access_token': 'test-token'},
    );
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{}', 200)),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
    AuthApi.instance.setHttpClientForTesting(null);
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  MamMasterAccount buildMaster() => MamMasterAccount(
    name: 'Naveen Test',
    login: '3671',
    profitShare: 20,
    leverage: '1:500',
    balance: 991.63,
    status: 'Active',
    risk: 'Medium',
    payout: 'Monthly',
    allocationMethod: r'real\vip-USD-A',
    investorsCount: 2,
    totalAum: 991.63,
    monthlyGain: 0.0,
  );

  testWidgets('MamColors and master card action texts adapt to dark theme', (
    tester,
  ) async {
    late MamColors darkColors;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              darkColors = MamColors.of(context);
              return SingleChildScrollView(
                child: MamMasterNodeCard(
                  master: buildMaster(),
                  isUpdatingStatus: false,
                  onTap: () {},
                  onDeposit: () {},
                  onWithdraw: () {},
                  onToggleStatus: () {},
                  onOpenQuotes: () {},
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(darkColors.blue, MamColors.brandBlueDark);
    expect(darkColors.blue, isNot(MamColors.brandBlue));

    final depositText = tester.widget<Text>(find.text('Deposit Funds'));
    expect(depositText.style?.color, MamColors.brandBlueDark);

    final quotesText = tester.widget<Text>(find.text('Quotes'));
    expect(quotesText.style?.color, MamColors.brandBlueDark);

    final quotesIcon = tester.widget<Icon>(
      find.byIcon(LucideIcons.candlestickChart),
    );
    expect(quotesIcon.color, MamColors.brandBlueDark);

    final walletIcon = tester.widget<Icon>(find.byIcon(LucideIcons.wallet));
    expect(walletIcon.color, MamColors.brandBlueDark);

    expect(find.text('MT5 Account: 3671'), findsOneWidget);
    expect(find.textContaining(r'real\vip-USD-A'), findsNothing);
  });

  testWidgets('MamColors and master card action texts preserve light theme', (
    tester,
  ) async {
    late MamColors lightColors;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              lightColors = MamColors.of(context);
              return SingleChildScrollView(
                child: MamMasterNodeCard(
                  master: buildMaster(),
                  isUpdatingStatus: false,
                  onTap: () {},
                  onDeposit: () {},
                  onWithdraw: () {},
                  onToggleStatus: () {},
                  onOpenQuotes: () {},
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(lightColors.blue, MamColors.brandBlue);

    final depositText = tester.widget<Text>(find.text('Deposit Funds'));
    expect(depositText.style?.color, MamColors.brandBlue);

    final quotesText = tester.widget<Text>(find.text('Quotes'));
    expect(quotesText.style?.color, MamColors.brandBlue);
  });

  testWidgets('MamMasterNodeWorkspace hides header when showBackButton is false', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MamMasterNodeWorkspace(
          master: buildMaster(),
          showBackButton: false,
          onBack: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Master Node Workspace'), findsNothing);
    expect(find.text('MT5 Master #3671'), findsNothing);
    expect(find.byTooltip('Back'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MamMasterNodeWorkspace(
          master: buildMaster(),
          showBackButton: true,
          onBack: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Master Node Workspace'), findsOneWidget);
    expect(find.text('MT5 Master #3671'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets(
    'Investor List wraps tightly for few investors and expands up to 92% height for many investors',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var investorCount = 1;
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.contains('investors')) {
            return http.Response(
              jsonEncode({
                'results': List.generate(investorCount, (index) {
                  return {
                    'account_id': '${3681 + index}',
                    'account_name': 'Naveen Test - Investment ${index + 1}',
                    'email': 'mohanprasath@vtindex.com',
                    'balance': 41.47,
                    'equity': 41.47,
                    'credit': 0.0,
                    'profit': 0.0,
                    'leverage': '1:500',
                    'group': r'real\vip-USD-A',
                    'country': '',
                    'created_at': '2026-12-09T09:30:52.694976Z',
                    'manager_allow_copy': true,
                  };
                }),
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showMamManageInvestorsSheet(
                    context,
                    master: buildMaster(),
                    onInvestorCountSynced: (_) {},
                  );
                },
                child: const Text('Open Investors'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Investors'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(find.text('Investor List'), findsOneWidget);
      expect(find.text('TOTAL INVESTORS'), findsOneWidget);
      expect(find.text('ACTIVE MIRRORS'), findsOneWidget);
      expect(find.text('POOLED BALANCE'), findsNothing);
      expect(find.text('TOTAL EQUITY'), findsNothing);
      expect(find.text('AGGREGATE FLOATING P/L'), findsNothing);
      expect(find.text('ALLOCATION METHOD'), findsNothing);

      final compactHeight = tester
          .getSize(
            find.ancestor(
              of: find.text('Investor List'),
              matching: find.byType(Container),
            ).first,
          )
          .height;
      expect(compactHeight, lessThan(900 * 0.70));

      await tester.tap(find.text('Naveen Test - Investment 1'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Leverage'), findsOneWidget);
      expect(find.text('Trading Group'), findsNothing);
      expect(find.text(r'real\vip-USD-A'), findsNothing);

      // Reopen with 12 investors and verify the sheet expands to maxHeight (92%).
      Navigator.of(tester.element(find.text('Investor List'))).pop();
      await tester.pump(const Duration(milliseconds: 300));
      investorCount = 12;

      await tester.tap(find.text('Open Investors'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }

      final fullHeight = tester
          .getSize(
            find.ancestor(
              of: find.text('Investor List'),
              matching: find.byType(Container),
            ).first,
          )
          .height;
      expect(fullHeight, closeTo(900 * 0.92, 1.0));
    },
  );

  testWidgets(
    'MamPage Deposit and Withdraw redirect via callbacks without opening FundsActionDialog',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/user-mam-accounts/')) {
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'account_id': '3671',
                    'account_name': 'Naveen Test',
                    'profit_sharing_percentage': 20,
                    'leverage': '1:500',
                    'balance': 991.63,
                    'is_trading_enabled': true,
                    'risk_level': 'medium',
                    'payout_frequency': 'weekly',
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path.contains('investors')) {
            return http.Response(jsonEncode({'results': []}), 200);
          }
          return http.Response('{}', 200);
        }),
      );

      String? depositAccountId;
      String? withdrawAccountId;

      await tester.pumpWidget(
        MaterialApp(
          home: MamPage(
            initialTab: 0,
            onOpenDeposit: (accountId, _) => depositAccountId = accountId,
            onOpenWithdraw: (accountId, _) => withdrawAccountId = accountId,
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
        if (find.text('Naveen Test').evaluate().isNotEmpty) break;
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Naveen Test'), findsOneWidget);

      await tester.ensureVisible(find.text('Deposit Funds').first);
      await tester.tap(find.text('Deposit Funds').first);
      await tester.pump();
      expect(depositAccountId, '3671');
      expect(find.byType(FundsActionDialog), findsNothing);

      await tester.ensureVisible(find.text('Withdraw Funds').first);
      await tester.tap(find.text('Withdraw Funds').first);
      await tester.pump();
      expect(withdrawAccountId, '3671');
      expect(find.byType(FundsActionDialog), findsNothing);
    },
  );

  testWidgets(
    'MamMasterNodeWorkspace standalone Quick Fund and Withdraw push full-page BrokerFundsPage instead of FundsActionDialog',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: MamMasterNodeWorkspace(master: buildMaster())),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Quick Fund'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(FundsActionDialog), findsNothing);
      expect(find.byType(BrokerFundsPage), findsOneWidget);
    },
  );

  testWidgets(
    'MamInvestorPage opens Edit Copy Multipliers even when account-coefficient GET fails and saves via save-coefficient',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Map<String, dynamic>? savedBody;
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.contains('account-coefficient/')) {
            return http.Response('{}', 404);
          }
          if (path.contains('save-coefficient/')) {
            savedBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(jsonEncode({'status': 'ok'}), 200);
          }
          if (path.contains('open-positions/') ||
              path.contains('get-trading-positions/')) {
            return http.Response(jsonEncode({'positions': []}), 200);
          }
          if (path.contains('trade-pattern-analysis/')) {
            return http.Response(jsonEncode({'patterns': []}), 200);
          }
          return http.Response('{}', 200);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const MamInvestorPage(
            showBackButton: false,
            initialAccountId: '3511',
            initialAccountDetails: {
              'account_id': '3511',
              'master_account_id': '3671',
              'name': 'Naveen Test - Investment',
              'balance': 41.47,
              'profit': 0.0,
              'profit_share': 20.0,
              'risk_level': 'medium',
              'leverage': '1:1',
              'copy_mode': 'balance_ratio',
              'copy_factor': 1.0,
              'dual_trade_enabled': false,
              'multi_trade_count': 1,
              'investor_allow_copy': true,
              'status': 'Copying',
            },
          ),
        ),
      );

      await tester.scrollUntilVisible(
        find.text('Edit Copy Multipliers'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      await tester.tap(find.text('Edit Copy Multipliers'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(find.text('The request failed. Please try again.'), findsNothing);
      expect(find.byType(EditCopyMultipliersModal), findsOneWidget);

      await tester.tap(find.text('FIXED RATIO'));
      await tester.pump();
      await tester.tap(find.text('1.50x'));
      await tester.pump();
      await tester.tap(find.text('DEPLOY CONFIGURATION'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(savedBody, isNotNull);
      expect(savedBody!['account_id'], '3511');
      expect(savedBody!['mode'], 'fixed_multiple');
      expect(savedBody!['factor'], 1.5);
      expect(find.byType(EditCopyMultipliersModal), findsNothing);
      expect(find.text('1.50x Ratio'), findsOneWidget);

      // Drain any pending WebSocket connect timeout timer.
      await tester.pump(const Duration(seconds: 13));
    },
  );
}
