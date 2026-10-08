class Customer {
  final String id;
  final String name;
  final String phone;
  final double totalDebt;
  final String createdAt;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.totalDebt,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'phone': phone.isEmpty ? null : phone,
    'total_debt': totalDebt,
    'created_at': createdAt,
  };

  factory Customer.fromMap(Map<String, dynamic> map) => Customer(
    id: map['id'] as String,
    name: map['name'] as String? ?? '',
    phone: map['phone'] as String? ?? '',
    totalDebt: (map['total_debt'] as num?)?.toDouble() ?? 0.0,
    createdAt: map['created_at'] as String? ?? '',
  );

  Customer copyWith({
    String? id,
    String? name,
    String? phone,
    double? totalDebt,
    String? createdAt,
  }) => Customer(
    id: id ?? this.id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    totalDebt: totalDebt ?? this.totalDebt,
    createdAt: createdAt ?? this.createdAt,
  );
}

enum DebtLogType { charge, payment }

class DebtLog {
  final String id;
  final String customerId;
  final String? transactionId;
  final double amount;
  final DebtLogType type;
  final String date;
  final String? note;

  const DebtLog({
    required this.id,
    required this.customerId,
    this.transactionId,
    required this.amount,
    required this.type,
    required this.date,
    this.note,
  });

  factory DebtLog.fromMap(Map<String, dynamic> map) => DebtLog(
    id: map['id'] as String,
    customerId: map['customer_id'] as String,
    transactionId: map['transaction_id'] as String?,
    amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    type: (map['type'] as String?) == 'payment'
        ? DebtLogType.payment
        : DebtLogType.charge,
    date: map['date'] as String? ?? '',
    note: map['note'] as String?,
  );
}
