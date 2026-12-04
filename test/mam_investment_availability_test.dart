import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/pages/mam/widgets/mam_modals.dart';

void main() {
  testWidgets('manager profile does not enable an unavailable investment', (
    tester,
  ) async {
    var investTapped = false;
    const unavailableMessage =
        'Investing is unavailable until the live allocation service is connected.';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ManagerPerformanceProfileModal(
            manager: const MamManagerProfileData(
              name: 'Manager',
              login: '12345',
            ),
            onInvestTap: () => investTapped = true,
            investmentUnavailableMessage: unavailableMessage,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final investmentButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'INVESTMENT UNAVAILABLE'),
    );
    expect(investmentButton.onPressed, isNull);
    expect(find.text('Manager'), findsOneWidget);
    expect(find.text(unavailableMessage), findsOneWidget);

    await tester.tap(find.text('INVESTMENT UNAVAILABLE'));
    await tester.pump();
    expect(investTapped, isFalse);
  });
}
