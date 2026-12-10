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

  test('compareAppVersionStrings compares multi-segment versions numerically', () {
    expect(compareAppVersionStrings('1.1.2.2026.12.08', '1.0.1'), greaterThan(0));
    expect(compareAppVersionStrings('1.0.1', '1.1.2.2026.12.08'), lessThan(0));
    expect(compareAppVersionStrings('1.1.2.2026.12.08', '1.1.2.2026.12.08'), 0);
    expect(compareAppVersionStrings('1.0.10', '1.0.2'), greaterThan(0));
    expect(compareAppVersionStrings('v1.0.1+1', '1.0.1.0'), 0);
  });

  test('isAppReleaseNewer detects newer versionName even when versionCode matches', () {
    expect(
      isAppReleaseNewer(
        installedVersion: '1.0.1',
        installedBuild: 1,
        candidateVersion: '1.1.2.2026.12.08',
        candidateBuild: 1,
      ),
      isTrue,
    );
    expect(
      isAppReleaseNewer(
        installedVersion: '1.1.2.2026.12.08',
        installedBuild: 1,
        candidateVersion: '1.1.2.2026.12.08',
        candidateBuild: 1,
      ),
      isFalse,
    );
    expect(
      isAppReleaseNewer(
        installedVersion: '1.1.2.2026.12.08',
        installedBuild: 1,
        candidateVersion: '1.0.1',
        candidateBuild: 1,
      ),
      isFalse,
    );
    expect(
      isAppReleaseNewer(
        installedVersion: '1.0.1',
        installedBuild: 1,
        candidateVersion: '1.0.1',
        candidateBuild: 2,
      ),
      isTrue,
    );
    expect(
      isAppReleaseNewer(
        installedVersion: '1.0.1',
        installedBuild: 2,
        candidateVersion: '1.1.2.2026.12.08',
        candidateBuild: 1,
      ),
      isFalse,
    );
    expect(
      isAppReleaseNewer(
        installedVersion: '1.0.1',
        installedBuild: 1,
        candidateVersion: '1.1.2.2026.12.08',
        candidateBuild: null,
      ),
      isTrue,
    );
  });

  test('isMajorAppVersionChanged only triggers when first digit increases', () {
    expect(
      isMajorAppVersionChanged('1.1.3.9.2026.12.10', '2.0.0.2026.12.10'),
      isTrue,
    );
    expect(isMajorAppVersionChanged('v1.0.0+1', 'v2.0.0+1'), isTrue);
    expect(isMajorAppVersionChanged('1.1.3.9', '1.2.0.0'), isFalse);
    expect(isMajorAppVersionChanged('2.0.0', '1.9.9'), isFalse);
    expect(parseMajorAppVersion('v3.4.5+10'), 3);
  });

  testWidgets('BrokerVersionManagementPage renders update menu cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const Scaffold(body: BrokerVersionManagementPage()),
      ),
    );
    await tester.pump();

    expect(find.text('VERSION MANAGEMENT'), findsOneWidget);
    expect(find.text('Software updates'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
