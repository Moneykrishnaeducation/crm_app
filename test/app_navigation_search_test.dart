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

    test('returns all destinations for an empty query', () {
      expect(
        AppNavigationRegistry.searchActions(''),
        hasLength(AppNavigationRegistry.destinations.length),
      );
    });
  });
}
