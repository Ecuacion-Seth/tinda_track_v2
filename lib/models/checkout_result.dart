import '../services/receipt_printer_service.dart';

/// Encapsulates the settled financial summary of a completed POS transaction.
class CheckoutResult {
  final double cashReceived;
  final double change;
  final String transactionId;
  final List<ReceiptLine> items;
  final double subtotal;
  final double discountAmount;
  final String discountLabel;
  final double total;
  final bool isUtang;

  const CheckoutResult({
    required this.cashReceived,
    required this.change,
    required this.transactionId,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.discountLabel,
    required this.total,
    this.isUtang = false,
  });
}
