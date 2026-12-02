import 'package:crm_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Download Center lists all MT5 platforms and server details', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: BrokerDownloadCenterPage())),
    );

    expect(find.text('Download Center'), findsOneWidget);
    expect(find.text('VTIndex Windows installer'), findsOneWidget);
    expect(find.text('Official MetaQuotes package'), findsOneWidget);
    expect(find.text('MetaQuotes APK download'), findsOneWidget);
    expect(find.text('Official MetaQuotes app'), findsOneWidget);
    expect(find.text('VTindex-MT5'), findsOneWidget);
    expect(find.text('Used for live and demo accounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android APK action requires explicit confirmation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: BrokerDownloadCenterPage())),
    );

    await tester.ensureVisible(find.text('Download APK'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.widgetWithText(FilledButton, 'Download APK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Confirm download'), findsOneWidget);
    expect(
      find.textContaining('The file will download in VTIndex'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Confirm download'), findsNothing);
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
      const MaterialApp(home: Scaffold(body: BrokerDownloadCenterPage())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Windows'), findsWidgets);
    expect(find.text('iPhone'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
