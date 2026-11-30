import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/utils/financial_value_parser.dart';

void main() {
  group('parseFinancialNumber', () {
    test('parses numeric and formatted positive values', () {
      expect(parseFinancialNumber(125.5), 125.5);
      expect(parseFinancialNumber(r'$1,234.56'), 1234.56);
      expect(parseFinancialNumber('USD 1,234.56'), 1234.56);
    });

    test('preserves explicit negative values', () {
      expect(parseFinancialNumber('-1,234.56'), -1234.56);
      expect(parseFinancialNumber(r'-$1,234.56'), -1234.56);
    });

    test('parses accounting parentheses as negative values', () {
      expect(parseFinancialNumber('(1,234.56)'), -1234.56);
      expect(parseFinancialNumber('USD (1,234.56)'), -1234.56);
      expect(parseFinancialNumber(r'($1,234.56)'), -1234.56);
    });

    test('rejects missing, malformed and non-finite values', () {
      expect(parseFinancialNumber(null), isNull);
      expect(parseFinancialNumber(''), isNull);
      expect(parseFinancialNumber('not-a-number'), isNull);
      expect(parseFinancialNumber(double.infinity), isNull);
      expect(parseFinancialNumber(double.nan), isNull);
    });
  });
}
