import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/item.dart';
import '../repositories/sales_repository.dart';

enum CheckoutStatus { idle, processing, success, failure }

enum CartDiscountType { none, seniorPwd, percentage, customFixed }

class CartDiscountInfo {
  final CartDiscountType type;
  final double value;
  final String label;

  const CartDiscountInfo({
    this.type = CartDiscountType.none,
    this.value = 0.0,
    this.label = 'None',
  });
}

class CartProvider extends ChangeNotifier {
  final SalesRepository _salesRepository;

  /// Keyed by CartItem.key for deduplication.
  final Map<String, CartItem> _lines = {};
  CheckoutStatus _status = CheckoutStatus.idle;
  String? _lastError;

  CartDiscountInfo _discountInfo = const CartDiscountInfo();
  double _discountAmount = 0.0;

  CartProvider(this._salesRepository);

  /// Snapshot of cart lines in insertion order.
  List<CartItem> get lines => List.unmodifiable(_lines.values);

  double get subtotal => _lines.values.fold(0, (sum, l) => sum + l.totalPrice);
  CartDiscountInfo get discountInfo => _discountInfo;
  double get discountAmount => _discountAmount;
  double get total => (subtotal - _discountAmount).clamp(0.0, double.infinity);
  int get itemCount => _lines.length;
  bool get isEmpty => _lines.isEmpty;
  CheckoutStatus get status => _status;
  String? get lastError => _lastError;

  void _recalculateDiscount() {
    switch (_discountInfo.type) {
      case CartDiscountType.none:
        _discountAmount = 0.0;
        break;
      case CartDiscountType.seniorPwd:
        // Statutory 20% Senior Citizen / PWD discount off basic commodities
        _discountAmount = (subtotal * 0.20).clamp(0.0, subtotal);
        break;
      case CartDiscountType.percentage:
        _discountAmount = (subtotal * (_discountInfo.value / 100.0)).clamp(0.0, subtotal);
        break;
      case CartDiscountType.customFixed:
        _discountAmount = _discountInfo.value.clamp(0.0, subtotal);
        break;
    }
  }

  /// Applies statutory 20% Senior Citizen / PWD discount.
  void applySeniorPwdDiscount() {
    _discountInfo = const CartDiscountInfo(
      type: CartDiscountType.seniorPwd,
      value: 20.0,
      label: 'Senior / PWD (20%)',
    );
    _recalculateDiscount();
    notifyListeners();
  }

  /// Applies custom percentage discount (e.g. 10%).
  void applyPercentageDiscount(double percent) {
    final clamped = percent.clamp(0.0, 100.0);
    _discountInfo = CartDiscountInfo(
      type: CartDiscountType.percentage,
      value: clamped,
      label: '${clamped.toStringAsFixed(0)}% Off',
    );
    _recalculateDiscount();
    notifyListeners();
  }

  /// Applies a fixed peso discount to the whole cart.
  void setDiscount(double amount) {
    applyFixedDiscount(amount);
  }

  /// Applies a custom fixed peso discount.
  void applyFixedDiscount(double amount) {
    _discountInfo = CartDiscountInfo(
      type: CartDiscountType.customFixed,
      value: amount,
      label: '₱${amount.toStringAsFixed(0)} Off',
    );
    _recalculateDiscount();
    notifyListeners();
  }

  void clearDiscount() {
    _discountInfo = const CartDiscountInfo();
    _discountAmount = 0.0;
    notifyListeners();
  }

  /// Adds [quantity] units of a catalog [item]. Returns false when the
  /// request exceeds available stock.
  bool addItem(Item item, {int quantity = 1}) {
    if (item.isOutOfStock || quantity <= 0) return false;
    final key = item.id;
    final existing = _lines[key];
    final newQuantity = (existing?.quantity ?? 0) + quantity;
    if (newQuantity > item.quantity) return false;

    if (existing != null) {
      existing.quantity = newQuantity;
    } else {
      _lines[key] = CartItem.fromItem(item, quantity: quantity);
    }
    _recalculateDiscount();
    notifyListeners();
    return true;
  }

  /// Adds an ad-hoc quick item (no catalog backing).
  void addQuickItem({required String label, required double price}) {
    final entry = CartItem.quick(label: label, price: price);
    final key = entry.key;
    if (_lines.containsKey(key)) {
      _lines[key]!.quantity++;
    } else {
      _lines[key] = entry;
    }
    _recalculateDiscount();
    notifyListeners();
  }

  void removeLine(String key) {
    _lines.remove(key);
    _recalculateDiscount();
    notifyListeners();
  }

  void setQuantity(String key, int quantity) {
    final line = _lines[key];
    if (line == null) return;
    if (quantity <= 0) {
      removeLine(key);
      return;
    }
    if (line.isQuick) {
      line.quantity = quantity;
    } else {
      line.quantity = quantity.clamp(0, line.item!.quantity);
    }
    _recalculateDiscount();
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    _status = CheckoutStatus.idle;
    _lastError = null;
    _discountInfo = const CartDiscountInfo();
    _discountAmount = 0.0;
    notifyListeners();
  }

  /// Atomically decrements stock and records the sale. On success clears cart.
  /// Pass [utangCustomerId] to charge the total to that customer's utang in
  /// the same database transaction as the sale.
  Future<bool> checkout({String? utangCustomerId, String? utangNote}) async {
    if (_lines.isEmpty) return false;
    _status = CheckoutStatus.processing;
    _lastError = null;
    notifyListeners();

    try {
      final transactionId = await _salesRepository.processCheckout(
        _lines.values
            .map(
              (line) => (
                item: line.item,
                quickLabel: line.quickLabel,
                unitPrice: line.unitPrice,
                unitCost: line.item?.costPrice ?? 0.0,
                quantitySold: line.quantity,
              ),
            )
            .toList(),
        totalDiscount: _discountAmount,
        debtCustomerId: utangCustomerId,
        debtNote: utangNote,
      );
      _status = CheckoutStatus.success;
      _lastTransactionId = transactionId;
      _lines.clear();
      _discountInfo = const CartDiscountInfo();
      _discountAmount = 0.0;
      return true;
    } catch (e) {
      _status = CheckoutStatus.failure;
      _lastError = e.toString();
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// The transaction ID from the most recent successful checkout (for utang).
  String? _lastTransactionId;
  String? get lastTransactionId => _lastTransactionId;
}
