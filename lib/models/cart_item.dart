import 'item.dart';

/// A line in the POS cart. Can be a catalog [Item] or a quick ad-hoc entry
/// (e.g., unbarcoded loose items like ice candy or eggs).
class CartItem {
  final Item? item; // null for ad-hoc quick items
  final String? quickLabel; // label shown when item is null
  final double quickPrice; // unit price for quick items (0 when item != null)
  int quantity;

  CartItem({this.item, this.quickLabel, this.quickPrice = 0, this.quantity = 1})
      : assert(
          item != null || (quickLabel != null && quickPrice > 0),
          'CartItem requires either an Item or a quickLabel+quickPrice',
        );

  /// Convenience constructor for catalog items.
  factory CartItem.fromItem(Item item, {int quantity = 1}) =>
      CartItem(item: item, quantity: quantity);

  /// Convenience constructor for unbarcoded quick entries.
  factory CartItem.quick({required String label, required double price}) =>
      CartItem(quickLabel: label, quickPrice: price);

  /// Unique key for deduplication in the cart map.
  String get key => item?.id ?? 'quick:$quickLabel:$quickPrice';

  bool get isQuick => item == null;

  String get displayName => item?.name ?? quickLabel ?? 'Quick Item';
  double get unitPrice => item?.price ?? quickPrice;
  double get totalPrice => unitPrice * quantity;

  bool canAdd(int additionalQty) {
    if (isQuick) return true; // no stock limit for ad-hoc items
    return quantity + additionalQty <= (item?.quantity ?? 0);
  }

  void addOne() {
    if (canAdd(1)) quantity++;
  }
}
