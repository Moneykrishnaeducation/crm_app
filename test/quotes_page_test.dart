import 'package:crm_app/pages/quotes_page.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/widgets/app_skeletonizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpUi(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async => http.Response('{}', 200)),
    );
    await AuthApi.instance
        .getUserTradingAccounts()
        .catchError((_) => <String, dynamic>{});
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  Widget buildQuotesApp({
    Brightness brightness = Brightness.light,
    List<QuotesAccountSource> initialAccounts = const <QuotesAccountSource>[],
  }) {
    return MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF174A8B),
          brightness: brightness,
        ),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: QuotesPage(initialAccounts: initialAccounts),
      ),
    );
  }

  testWidgets('renders header, skeleton loading, and market tabs without hardcoded data',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildQuotesApp());
    await tester.pump();

    expect(find.text('Market Quotes'), findsOneWidget);
    expect(find.text('SYNCING'), findsOneWidget);
    expect(find.byType(AppSkeletonizer), findsWidgets);
    expect(find.text('All'), findsWidgets);
    expect(find.text('Trading'), findsNothing);
    expect(find.text('Demo'), findsNothing);
    expect(find.text('PAMM'), findsNothing);
    expect(find.text('MAM'), findsNothing);
    expect(find.text('Favorites'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Favorites')).dx,
      lessThan(tester.getTopLeft(find.text('Forex')).dx),
    );
    expect(
      tester.getTopLeft(find.text('Forex')).dx,
      lessThan(tester.getTopLeft(find.text('Metals')).dx),
    );
    expect(find.text('Metals'), findsOneWidget);
    expect(find.text('Energy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides empty source category tabs and switches available ones cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      buildQuotesApp(
        initialAccounts: const [
          QuotesAccountSource(
            login: '3327',
            label: 'Main Trading',
            category: 'Trading',
          ),
          QuotesAccountSource(
            login: '3503',
            label: 'KRISNA PAMM',
            category: 'PAMM',
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('All'), findsWidgets);
    expect(find.text('Trading'), findsWidgets);
    expect(find.text('PAMM'), findsWidgets);
    expect(find.text('MAM'), findsNothing);

    await tester.ensureVisible(find.text('PAMM').first);
    await tester.tap(find.text('PAMM').first);
    await tester.pump();

    expect(find.text('#3503'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders cleanly on compact narrow width and dark theme',
      (tester) async {
    tester.view.physicalSize = const Size(340, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildQuotesApp(brightness: Brightness.dark));
    await _pumpUi(tester);

    expect(find.text('Market Quotes'), findsOneWidget);
    expect(find.text('No Active Account Logins'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows empty account state when API returns no accounts',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildQuotesApp());
    await _pumpUi(tester);

    expect(find.text('No Active Account Logins'), findsOneWidget);
    expect(
      find.text('No Trading, Demo, PAMM, or MAM account logins were found.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search bar supports typing and clearing query', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildQuotesApp());
    await _pumpUi(tester);

    await tester.enterText(find.byType(TextField), 'EUR');
    await _pumpUi(tester);

    expect(find.byTooltip('Clear search'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await _pumpUi(tester);

    expect(find.byTooltip('Clear search'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
