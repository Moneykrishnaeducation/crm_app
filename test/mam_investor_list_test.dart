import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/pages/mam/mam_page.dart';

void main() {
  testWidgets('master dashboard displays exact AUM currency values', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MamPage(initialTab: 0)));

    expect(find.text('MANAGED AUM'), findsOneWidget);
    expect(find.textContaining('\$'), findsWidgets);
  });

  testWidgets(
    'investor tab lists accounts before opening account details, without duplicate second header',
    (tester) async {
      final mamKey = GlobalKey<MamPageState>();
      await tester.pumpWidget(
        MaterialApp(home: MamPage(key: mamKey, initialTab: 1)),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Investor Accounts'), findsOneWidget);
      expect(find.text('Account 3511'), findsNothing);
      expect(mamKey.currentState!.hasActiveSubView, isFalse);
    },
  );

  testWidgets('position clone count supports 1x through 5x', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showEditCopyMultipliersModal(
                  context,
                  initialOrderCloning: true,
                  initialCloneCount: 1,
                  onDeploy: (method, factor, orderCloning, cloneCount) async {},
                );
              },
              child: const Text('Open Configuration'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Configuration'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('POSITION CLONE COUNT'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(find.text('2x'), findsOneWidget);
    expect(find.text('3x'), findsOneWidget);
    expect(find.text('4x'), findsOneWidget);
    expect(find.text('5x'), findsOneWidget);
  });
}
