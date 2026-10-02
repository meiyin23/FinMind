class AppCurrency {
  final String code;
  final String symbol;
  final String label;
  const AppCurrency(this.code, this.symbol, this.label);
}

const supportedCurrencies = [
  AppCurrency('MYR', 'RM', 'Malaysian Ringgit'),
  AppCurrency('USD', '\$', 'US Dollar'),
  AppCurrency('SGD', 'S\$', 'Singapore Dollar'),
  AppCurrency('GBP', '£', 'British Pound'),
  AppCurrency('EUR', '€', 'Euro'),
  AppCurrency('JPY', '¥', 'Japanese Yen'),
  AppCurrency('CNY', '¥', 'Chinese Yuan'),
  AppCurrency('AUD', 'A\$', 'Australian Dollar'),
  AppCurrency('IDR', 'Rp', 'Indonesian Rupiah'),
  AppCurrency('THB', '฿', 'Thai Baht'),
];

String currencySymbol(String code) {
  for (final c in supportedCurrencies) {
    if (c.code == code) return c.symbol;
  }
  return code;
}
