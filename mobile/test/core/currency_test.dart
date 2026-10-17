import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/currency.dart';

void main() {
  group('currencySymbol', () {
    test('returns the known symbol for a supported currency', () {
      expect(currencySymbol('MYR'), 'RM');
      expect(currencySymbol('USD'), '\$');
    });

    test('falls back to the raw code for an unsupported currency', () {
      expect(currencySymbol('XXX'), 'XXX');
    });

    test('every supported currency has a unique code', () {
      final codes = supportedCurrencies.map((c) => c.code).toList();
      expect(codes.toSet().length, codes.length);
    });
  });
}
