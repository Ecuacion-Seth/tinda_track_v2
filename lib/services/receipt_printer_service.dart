import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

class ReceiptLine {
  final String name;
  final int quantity;
  final double unitPrice;
  final double totalPrice;

  const ReceiptLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
  });
}

class ReceiptPrinterService {
  /// Builds a formatted plain-text receipt (e.g. for sharing or on-screen receipt preview).
  static String buildReceiptText({
    required String transactionId,
    required List<ReceiptLine> items,
    required double subtotal,
    required double discountAmount,
    String? discountLabel,
    required double total,
    double? cashReceived,
    double? change,
    DateTime? date,
    int width = 32, // standard 58mm printer width
  }) {
    final currency = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final dateFormat = DateFormat('yyyy-MM-dd • h:mm a');
    final formattedDate = dateFormat.format(date ?? DateTime.now());
    final divider = '=' * width;
    final thinDivider = '-' * width;

    final buffer = StringBuffer();
    buffer.writeln(divider);
    buffer.writeln(_centerText('TINDATRACK POS', width));
    buffer.writeln(_centerText('Sari-Sari Store', width));
    buffer.writeln(divider);
    buffer.writeln('Date: $formattedDate');
    buffer.writeln('Receipt #: ${transactionId.length > 12 ? transactionId.substring(0, 12) : transactionId}');
    buffer.writeln(thinDivider);
    buffer.writeln(_padRow('ITEM', 'QTY', 'AMOUNT', width));
    buffer.writeln(thinDivider);

    for (final item in items) {
      final name = item.name.length > (width - 14)
          ? '${item.name.substring(0, width - 17)}...'
          : item.name;
      final priceStr = currency.format(item.totalPrice);
      buffer.writeln(_padRow(name, 'x${item.quantity}', priceStr, width));
    }

    buffer.writeln(thinDivider);
    buffer.writeln(_padTwoColumn('Subtotal:', currency.format(subtotal), width));

    if (discountAmount > 0) {
      final label = discountLabel != null && discountLabel.isNotEmpty
          ? 'Discount ($discountLabel):'
          : 'Discount:';
      buffer.writeln(_padTwoColumn(label, '-${currency.format(discountAmount)}', width));
    }

    buffer.writeln(thinDivider);
    buffer.writeln(_padTwoColumn('TOTAL DUE:', currency.format(total), width));

    if (cashReceived != null && cashReceived > 0) {
      buffer.writeln(_padTwoColumn('Cash Tendered:', currency.format(cashReceived), width));
      if (change != null) {
        buffer.writeln(_padTwoColumn('Change:', currency.format(change), width));
      }
    }

    buffer.writeln(divider);
    buffer.writeln(_centerText('Maraming Salamat Po!', width));
    buffer.writeln(_centerText('Please come again.', width));
    buffer.writeln(divider);

    return buffer.toString();
  }

  /// Generates standard ESC/POS thermal command bytes for 58mm (32 chars)
  /// or 80mm (48 chars) thermal mini receipt printers.
  static Uint8List buildEscPosBytes({
    required String transactionId,
    required List<ReceiptLine> items,
    required double subtotal,
    required double discountAmount,
    String? discountLabel,
    required double total,
    double? cashReceived,
    double? change,
    DateTime? date,
    bool is80mm = false,
  }) {
    final width = is80mm ? 48 : 32;
    final bytes = <int>[];

    // ESC @: Initialize printer
    bytes.addAll([0x1B, 0x40]);

    // Center header
    bytes.addAll([0x1B, 0x61, 0x01]); // Center align
    bytes.addAll([0x1B, 0x21, 0x20]); // Double width
    bytes.addAll(utf8.encode('TINDATRACK POS\n'));
    bytes.addAll([0x1B, 0x21, 0x00]); // Reset font
    bytes.addAll(utf8.encode('Sari-Sari Store\n'));
    bytes.addAll(utf8.encode('${'=' * width}\n'));

    // Left align transaction details
    bytes.addAll([0x1B, 0x61, 0x00]); // Left align
    final textContent = buildReceiptText(
      transactionId: transactionId,
      items: items,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountLabel: discountLabel,
      total: total,
      cashReceived: cashReceived,
      change: change,
      date: date,
      width: width,
    );

    // Skip the first three duplicate header lines that we just printed in double width
    final lines = textContent.split('\n');
    final bodyLines = lines.skip(4).join('\n');
    bytes.addAll(utf8.encode('$bodyLines\n'));

    // ESC d 3: Feed 3 lines
    bytes.addAll([0x1B, 0x64, 0x03]);

    // GS V 1: Partial paper cut (if printer has auto-cutter)
    bytes.addAll([0x1D, 0x56, 0x01]);

    return Uint8List.fromList(bytes);
  }

  static String _centerText(String text, int width) {
    if (text.length >= width) return text;
    final leftPadding = (width - text.length) ~/ 2;
    return ' ' * leftPadding + text;
  }

  static String _padTwoColumn(String left, String right, int width) {
    final available = width - left.length;
    if (available <= right.length) {
      return '$left $right';
    }
    return left + ' ' * (available - right.length) + right;
  }

  static String _padRow(String col1, String col2, String col3, int width) {
    // col1 (name): 55%, col2 (qty): 15%, col3 (amount): 30%
    final c2Width = 5;
    final c3Width = 9;
    final c1Width = width - c2Width - c3Width - 2;

    final trimmed1 = col1.padRight(c1Width).substring(0, c1Width);
    final trimmed2 = col2.padRight(c2Width).substring(0, c2Width);
    final trimmed3 = col3.padLeft(c3Width);

    return '$trimmed1 $trimmed2 $trimmed3';
  }
}
