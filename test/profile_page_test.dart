import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/pages/profile_page.dart';

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void _noop() {}
void _noopSelect(String _) {}

Widget _buildProfile() => const MaterialApp(
  home: Scaffold(
    body: BrokerProfilePage(onBack: _noop, onSelectPage: _noopSelect),
  ),
);

void main() {
  testWidgets('profile overview does not invent identity or verification data', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    expect(find.byType(BrokerProfilePage), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Personal Details'), findsOneWidget);
    expect(find.text('Verification'), findsOneWidget);
    expect(find.text('Payment Methods'), findsOneWidget);
    expect(find.text('INR-DEVOP B'), findsNothing);
    expect(find.text('iyyanar@vtindex.com'), findsNothing);
    expect(find.text('7894561235'), findsNothing);
    expect(find.text('Verified'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('personal details and verification tabs show API-backed states', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    await tester.tap(find.text('Personal Details'));
    await _pumpUi(tester);
    expect(find.text('Full Legal Name'), findsOneWidget);
    expect(find.text('Residential Address'), findsOneWidget);
    await tester.tap(find.text('Verification'));
    await _pumpUi(tester);
    expect(find.text('Verification Documents'), findsOneWidget);
    expect(find.text('IDENTITY PROOF'), findsOneWidget);
    expect(find.text('ADDRESS PROOF'), findsOneWidget);
    expect(find.text('Approved'), findsNothing);
    expect(find.text('Document file'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('payment methods do not display sample bank or crypto details', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    await tester.tap(find.text('Payment Methods'));
    await _pumpUi(tester);
    expect(find.text('Payment Methods'), findsWidgets);
    expect(find.text('State Bank of India (SBI)'), findsNothing);
    expect(find.text('****3456'), findsNothing);
    expect(find.text('UNANG · 123456789asd'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile remains usable on narrow and desktop widths', (tester) async {
    for (final size in const [Size(320, 800), Size(1024, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_buildProfile());
      await _pumpUi(tester);
      expect(find.byType(BrokerProfilePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });
}
