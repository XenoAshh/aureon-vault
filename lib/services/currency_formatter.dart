import 'package:intl/intl.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  /// Live USD -> INR exchange rate (refreshed online, persisted locally).
  static double inrPerUsd = 85.0;

  static final NumberFormat _inrWhole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static double usdToInr(double usd) {
    if (usd <= 0.001) return 0.0;
    return usd * inrPerUsd;
  }

  static String formatInr(double amountInr) {
    if (amountInr <= 0.5) return '₹0';
    return _inrWhole.format(amountInr.round());
  }

  static String formatUsdAsInr(double amountUsd) {
    if (amountUsd <= 0.001) return '₹0';
    return formatInr(usdToInr(amountUsd));
  }

  static String formatCompactInr(double amountInr) {
    if (amountInr <= 0.5) return '₹0';
    if (amountInr >= 10000000) {
      return '₹${(amountInr / 10000000).toStringAsFixed(2)} Cr';
    }
    if (amountInr >= 100000) {
      return '₹${(amountInr / 100000).toStringAsFixed(2)}L';
    }
    return formatInr(amountInr);
  }

  static String convertWorthTextToInr(String rawWorthText, double worthUsd) {
    if (worthUsd > 0.001) {
      return formatUsdAsInr(worthUsd);
    }
    final cleaned = rawWorthText.trim();
    if (cleaned.isEmpty ||
        cleaned.toUpperCase() == 'FREE' ||
        cleaned.toUpperCase() == 'N/A') {
      return 'FREE';
    }
    if (cleaned.contains('₹')) return cleaned;
    final parsed = double.tryParse(cleaned.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (parsed != null && parsed > 0.001) {
      return formatUsdAsInr(parsed);
    }
    return 'FREE';
  }
}
