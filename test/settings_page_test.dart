import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/main.dart';

void main() {
  testWidgets('settings groups options and keeps their navigation working', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    final selectedPages = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.linux),
        home: Scaffold(
          body: BrokerSettingsPage(
            themeMode: ThemeMode.dark,
            onSelectPage: (page) => selectedPages.add(page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Personalize your app experience, privacy, and preferences.'),
      findsOneWidget,
    );
    expect(find.text('PREFERENCES'), findsOneWidget);
    expect(find.text('APPLICATION'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Smooth Display'), findsNothing);
    expect(find.text('App version'), findsOneWidget);
    expect(find.text('Sub-version'), findsNothing);

    final chevrons = find.byIcon(LucideIcons.chevronRight);
    final themeChevronX = tester.getTopLeft(chevrons.at(0)).dx;
    final privacyChevronX = tester.getTopLeft(chevrons.at(1)).dx;
    expect(themeChevronX, privacyChevronX);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(selectedPages, ['Theme Mode']);

    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(selectedPages, ['Theme Mode', 'Privacy Policy']);
    expect(find.text('Log Out'), findsOneWidget);
  });
}
