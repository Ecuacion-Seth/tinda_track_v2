class Item {
  final String id;
  final String name;
  final String categoryId;
  final double price;
  final double costPrice; // wholesale / purchase cost per unit
  final int quantity;
  final String? barcode;
  final String? imagePath;
  final int lowStockThreshold;
  final String updatedAt;
  final String? expirationDate; // ISO-8601 date string (yyyy-MM-dd), optional

  final String? parentItemId; // parent bulk item ID (for tingi / retail items)
  final int piecesPerUnit; // number of pieces per 1 parent unit (default: 1)

  const Item({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.price,
    this.costPrice = 0.0,
    required this.quantity,
    this.barcode,
    this.imagePath,
    this.lowStockThreshold = 5,
    required this.updatedAt,
    this.expirationDate,
    this.parentItemId,
    this.piecesPerUnit = 1,
  });

  bool get isLowStock => quantity <= lowStockThreshold;
  bool get isOutOfStock => quantity <= 0;
  bool get isTingi => parentItemId != null && parentItemId!.isNotEmpty;

  /// Gross profit per unit sold.
  double get profitPerUnit => price - costPrice;

  /// True when the item has an expiry date that is before today.
  bool get isExpired {
    if (expirationDate == null) return false;
    final expiry = DateTime.tryParse(expirationDate!);
    if (expiry == null) return false;
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);
    return expiry.isBefore(startOfToday);
  }

  /// True when the item has an expiry set and it falls within [daysAhead] or is already past expiry.
  bool isExpiringSoon({int daysAhead = 7}) {
    if (expirationDate == null) return false;
    final expiry = DateTime.tryParse(expirationDate!);
    if (expiry == null) return false;
    final now = DateTime.now();
    return expiry.isBefore(now.add(Duration(days: daysAhead)));
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'category_id': categoryId,
    'price': price,
    'cost_price': costPrice,
    'quantity': quantity,
    'barcode': (barcode == null || barcode!.isEmpty) ? null : barcode,
    'image_path': imagePath,
    'low_stock_threshold': lowStockThreshold,
    'updated_at': updatedAt,
    'expiration_date': expirationDate,
    'parent_item_id': parentItemId,
    'pieces_per_unit': piecesPerUnit,
  };

  factory Item.fromMap(Map<String, dynamic> map) {
    return Item(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      categoryId: map['category_id'] as String? ?? '',
      price: _toDouble(map['price']),
      costPrice: _toDouble(map['cost_price']),
      quantity: _toInt(map['quantity']),
      barcode: map['barcode'] as String?,
      imagePath: map['image_path'] as String?,
      lowStockThreshold: _toInt(map['low_stock_threshold'], fallback: 5),
      updatedAt:
          map['updated_at'] as String? ?? DateTime.now().toIso8601String(),
      expirationDate: map['expiration_date'] as String?,
      parentItemId: map['parent_item_id'] as String?,
      piecesPerUnit: _toInt(map['pieces_per_unit'], fallback: 1),
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static int _toInt(dynamic value, {int fallback = 0}) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  Item copyWith({
    String? id,
    String? name,
    String? categoryId,
    double? price,
    double? costPrice,
    int? quantity,
    Object? barcode = _sentinel,
    Object? imagePath = _sentinel,
    int? lowStockThreshold,
    String? updatedAt,
    Object? expirationDate = _sentinel,
    Object? parentItemId = _sentinel,
    int? piecesPerUnit,
  }) {
    return Item(
      id: id ?? this.id,
      name: name ?? this.name,
      categoryId: categoryId ?? this.categoryId,
      price: price ?? this.price,
      costPrice: costPrice ?? this.costPrice,
      quantity: quantity ?? this.quantity,
      barcode: barcode == _sentinel ? this.barcode : barcode as String?,
      imagePath: imagePath == _sentinel ? this.imagePath : imagePath as String?,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      updatedAt: updatedAt ?? this.updatedAt,
      expirationDate: expirationDate == _sentinel
          ? this.expirationDate
          : expirationDate as String?,
      parentItemId: parentItemId == _sentinel
          ? this.parentItemId
          : parentItemId as String?,
      piecesPerUnit: piecesPerUnit ?? this.piecesPerUnit,
    );
  }

  static const _sentinel = Object();
}
