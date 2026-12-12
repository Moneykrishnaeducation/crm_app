import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_master_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

void main() {
  MamMasterAccount buildMaster() => MamMasterAccount(
    name: 'Naveen Test',
    login: '3671',
    profitShare: 20,
    leverage: '1:500',
    balance: 991.63,
    status: 'Active',
    risk: 'Medium',
    payout: 'Monthly',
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
}
