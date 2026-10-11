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
  AppCurrency('PHP', '₱', 'Philippine Peso'),
  AppCurrency('VND', '₫', 'Vietnamese Dong'),
  AppCurrency('KRW', '₩', 'South Korean Won'),
  AppCurrency('HKD', 'HK\$', 'Hong Kong Dollar'),
  AppCurrency('TWD', 'NT\$', 'New Taiwan Dollar'),
  AppCurrency('INR', '₹', 'Indian Rupee'),
  AppCurrency('PKR', '₨', 'Pakistani Rupee'),
  AppCurrency('BDT', '৳', 'Bangladeshi Taka'),
  AppCurrency('LKR', 'Rs', 'Sri Lankan Rupee'),
  AppCurrency('NPR', 'Rs', 'Nepalese Rupee'),
  AppCurrency('NZD', 'NZ\$', 'New Zealand Dollar'),
  AppCurrency('CAD', 'C\$', 'Canadian Dollar'),
  AppCurrency('CHF', 'CHF', 'Swiss Franc'),
  AppCurrency('SEK', 'kr', 'Swedish Krona'),
  AppCurrency('NOK', 'kr', 'Norwegian Krone'),
  AppCurrency('DKK', 'kr', 'Danish Krone'),
  AppCurrency('AED', 'د.إ', 'UAE Dirham'),
  AppCurrency('SAR', '﷼', 'Saudi Riyal'),
  AppCurrency('QAR', '﷼', 'Qatari Riyal'),
  AppCurrency('ZAR', 'R', 'South African Rand'),
  AppCurrency('BRL', 'R\$', 'Brazilian Real'),
  AppCurrency('MXN', '\$', 'Mexican Peso'),
  AppCurrency('TRY', '₺', 'Turkish Lira'),
  AppCurrency('RUB', '₽', 'Russian Ruble'),
  AppCurrency('BND', 'B\$', 'Brunei Dollar'),
  AppCurrency('KHR', '៛', 'Cambodian Riel'),
  AppCurrency('MMK', 'K', 'Myanmar Kyat'),
  AppCurrency('LAK', '₭', 'Laotian Kip'),
];

String currencySymbol(String code) {
  for (final c in supportedCurrencies) {
    if (c.code == code) return c.symbol;
  }
  return code;
}
