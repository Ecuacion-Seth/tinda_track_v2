class TransactionSummary {
  final String transactionId;
  final DateTime soldAt;
  final double total;
  final int lineCount;

  const TransactionSummary({
    required this.transactionId,
    required this.soldAt,
    required this.total,
    required this.lineCount,
  });

  factory TransactionSummary.fromMap(Map<String, dynamic> map) {
    return TransactionSummary(
      transactionId: map['transaction_id'] as String,
      soldAt:
          DateTime.tryParse(map['sold_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      total: (map['total'] as num?)?.toDouble() ?? 0.0,
      lineCount: (map['line_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class TransactionLine {
  final String itemName;
  final int quantity;
  final double totalPrice;

  const TransactionLine({
    required this.itemName,
    required this.quantity,
    required this.totalPrice,
  });

  factory TransactionLine.fromMap(Map<String, dynamic> map) {
    return TransactionLine(
      itemName: map['name'] as String? ?? 'Deleted item',
      quantity: (map['quantity_sold'] as num?)?.toInt() ?? 0,
      totalPrice: (map['total_price'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
