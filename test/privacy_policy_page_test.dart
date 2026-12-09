import 'package:crm_app/pages/privacy_policy_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders structured privacy policy sections and aligned contact rows',
    (tester) async {
      final launchedUris = <Uri>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: BrokerPrivacyPolicyPage(
              onLaunchUrl: (uri) async {
                launchedUris.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('LEGAL & DATA PROTECTION'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('FSC License · GB25205095'), findsOneWidget);
      expect(find.text('About This Policy'), findsOneWidget);
      expect(find.text('Protection of Personal Data'), findsOneWidget);

      // Verify policy prose uses justified alignment.
      final justifiedParagraphs = tester.widgetList<Text>(
        find.byWidgetPredicate(
          (widget) => widget is Text && widget.textAlign == TextAlign.justify,
        ),
      );
      expect(justifiedParagraphs.length, greaterThanOrEqualTo(6));

      // Verify hero CTA launches privacy policy URL and aligns full-width.
      final heroViewMoreButton = find.byType(FilledButton);
      expect(heroViewMoreButton, findsOneWidget);
      final buttonRect = tester.getRect(heroViewMoreButton);
      final textRect = tester.getRect(find.text('View More Details').first);
      expect(
        (buttonRect.center.dx - textRect.center.dx).abs(),
        lessThan(20),
      );
      await tester.tap(find.text('View More Details').first);
      await tester.pumpAndSettle();
      expect(
        launchedUris,
        contains(Uri.parse('https://vtindex.com/privacy-policy')),
      );

      // Verify lower sections & contact rows.
      expect(find.text('How We Safeguard Your Information'), findsOneWidget);
      expect(find.text('Secure Authentication'), findsOneWidget);
      expect(find.text('Tier-1 Server Architecture'), findsOneWidget);
      expect(find.text('Encrypted Financial Transactions'), findsOneWidget);
      expect(find.text('Cryptographic Key Management'), findsOneWidget);
      expect(find.text('Segregation of Client Information'), findsOneWidget);

      expect(find.text('Data Controller & Contact Inquiries'), findsOneWidget);
      expect(find.text('Registered Address'), findsOneWidget);
      expect(find.text('Support Email'), findsOneWidget);
      expect(find.text('Customer Support Line'), findsOneWidget);

      final emailFinder = find.text('support@vtindex.com');
      await tester.ensureVisible(emailFinder);
      await tester.pumpAndSettle();
      await tester.tap(emailFinder);
      await tester.pumpAndSettle();
      expect(launchedUris, contains(Uri.parse('mailto:support@vtindex.com')));

      final phoneFinder = find.text('+971544064001');
      await tester.ensureVisible(phoneFinder);
      await tester.pumpAndSettle();
      await tester.tap(phoneFinder);
      await tester.pumpAndSettle();
      expect(launchedUris, contains(Uri.parse('tel:+971544064001')));
    },
  );

  testWidgets('launches regulatory link and handles failed URL launch cleanly', (
    tester,
  ) async {
    final launchedUris = <Uri>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: Scaffold(
          body: BrokerPrivacyPolicyPage(
            onLaunchUrl: (uri) async {
              launchedUris.add(uri);
              return false;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final regulatoryFinder = find.text('Open Regulatory Information');
    await tester.ensureVisible(regulatoryFinder);
    await tester.pumpAndSettle();
    await tester.tap(regulatoryFinder);
    await tester.pumpAndSettle();

    expect(
      launchedUris,
      [Uri.parse('https://vtindex.com/regulatory-information')],
    );
    expect(find.text('Could not open this link.'), findsOneWidget);
  });
}
