import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/main.dart';

void main() {
  group('AppNavigationRegistry.searchActions', () {
    test('finds verification features by their common search term', () {
      final results = AppNavigationRegistry.searchActions('verification');

      expect(results, isNotEmpty);
      expect(
        results.map((item) => item.title),
        contains('Verification Documents'),
      );
      expect(
        results.where((item) => item.page == 'Profile Verification'),
        isNotEmpty,
      );
    });

    test('supports multi-term profile verification searches', () {
      final results = AppNavigationRegistry.searchActions('profile verification');

      expect(results, isNotEmpty);
      expect(results.first.title, 'Verification Documents');
      expect(results.first.page, 'Profile Verification');
    });

    test('matches acronyms and security-related synonyms', () {
      expect(
        AppNavigationRegistry.searchActions('KYC').map((item) => item.title),
        contains('Identity Verification'),
      );
      expect(
        AppNavigationRegistry.searchActions('trusted devices'),
        isNotEmpty,
      );
    });

    test('normalizes punctuation and whitespace', () {
      expect(
        AppNavigationRegistry.searchActions('  VERIFICATION   DOCUMENTS '),
        isNotEmpty,
      );
      expect(
        AppNavigationRegistry.searchActions('verification-documents').first.title,
        'Verification Documents',
      );
    });

    test('does not match arbitrary substrings inside tokens', () {
      final results = AppNavigationRegistry.searchActions('ade');
      expect(results.map((item) => item.title), isNot(contains('Trade Report')));
    });

    test('deduplicates aliases that open the same destination', () {
      final results = AppNavigationRegistry.searchActions('trading history');
      expect(results, hasLength(1));
      expect(results.single.page, 'Trade Report');
    });

    test('finds the direct ticket creation action without duplicate rows', () {
      final results = AppNavigationRegistry.searchActions('raise ticket');
      final ticketActions = results.where((item) => item.action == 'create_ticket');

      expect(ticketActions, hasLength(1));
      expect(ticketActions.single.title, 'Create Support Ticket');
    });

    test('includes More as a searchable primary destination', () {
      final results = AppNavigationRegistry.searchActions('more');

      expect(results.any((item) => item.page == 'More'), isTrue);
      expect(AppNavigationRegistry.containsPage('More'), isTrue);
    });

    test('returns all registered labels for an empty query', () {
      expect(
        AppNavigationRegistry.searchActions(''),
        hasLength(AppNavigationRegistry.destinations.length),
      );
    });
  });
}
