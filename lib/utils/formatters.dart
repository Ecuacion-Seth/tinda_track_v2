import 'package:intl/intl.dart';

/// Centralized formatting helpers for currency, numbers, dates, and relative timestamps.
class AppFormatters {
  static final NumberFormat _pesoCurrency = NumberFormat.currency(
    symbol: '₱',
    decimalDigits: 2,
  );

  static final NumberFormat _compactNumber = NumberFormat.compact();
  static final NumberFormat _decimalNumber = NumberFormat('#,##0.00');
  static final NumberFormat _integerNumber = NumberFormat('#,##0');

  /// Formats amount in Philippine Pesos: `₱1,250.00`.
  static String peso(num? amount) {
    if (amount == null) return '₱0.00';
    return _pesoCurrency.format(amount);
  }

  /// Formats compact peso: `₱1.2K`, `₱3.5M`.
  static String compactPeso(num? amount) {
    if (amount == null) return '₱0';
    return '₱${_compactNumber.format(amount)}';
  }

  /// Formats integer count with commas: `1,250`.
  static String count(int? count) {
    if (count == null) return '0';
    return _integerNumber.format(count);
  }

  /// Formats decimal number with commas: `1,250.50`.
  static String decimal(num? value) {
    if (value == null) return '0.00';
    return _decimalNumber.format(value);
  }

  /// Formats standard short date: `MMM d, yyyy` (e.g. `Oct 9, 2026`).
  static String date(DateTime? date) {
    if (date == null) return '';
    return DateFormat('MMM d, yyyy').format(date);
  }

  /// Formats ISO date string to `MMM d, yyyy`.
  static String isoDate(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '';
    final dt = DateTime.tryParse(isoString);
    return dt != null ? date(dt) : isoString;
  }

  /// Formats date & time: `MMM d, yyyy • h:mm a` (e.g. `Oct 9, 2026 • 2:30 PM`).
  static String dateTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    return DateFormat('MMM d, yyyy • h:mm a').format(dateTime);
  }

  /// Formats ISO date string to date & time.
  static String isoDateTime(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '';
    final dt = DateTime.tryParse(isoString);
    return dt != null ? dateTime(dt) : isoString;
  }

  /// Human-friendly relative time string (e.g. `Just now`, `5m ago`, `2h ago`, `Yesterday`, `3d ago`).
  static String timeAgo(DateTime? dateTime) {
    if (dateTime == null) return '';
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.isNegative) return 'Just now';
    if (difference.inSeconds < 60) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    if (difference.inDays == 1) return 'Yesterday';
    if (difference.inDays < 7) return '${difference.inDays}d ago';
    if (difference.inDays < 30) return '${(difference.inDays / 7).floor()}w ago';
    return date(dateTime);
  }

  /// Relative time string from ISO string.
  static String isoTimeAgo(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '';
    final dt = DateTime.tryParse(isoString);
    return dt != null ? timeAgo(dt) : isoString;
  }
}
