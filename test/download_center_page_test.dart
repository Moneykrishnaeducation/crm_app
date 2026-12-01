import 'package:crm_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Download Center lists all MT5 platforms and server details', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BrokerDownloadCenterPage()),
    );

    expect(find.text('Download Center'), findsOneWidget);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('macOS'), findsOneWidget);
    expect(find.text('Android'), findsOneWidget);
    expect(find.text('iPhone'), findsOneWidget);
    expect(find.text('VTindex-MT5'), findsOneWidget);
    expect(find.text('Used for live and demo accounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android APK action requires explicit confirmation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BrokerDownloadCenterPage()),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Download APK'));
    await tester.pumpAndSettle();

    expect(find.text('Download Android APK?'), findsOneWidget);
    expect(find.textContaining('not the Google Play Store'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Download Android APK?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Download Center remains usable on a narrow viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: BrokerDownloadCenterPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('iPhone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
