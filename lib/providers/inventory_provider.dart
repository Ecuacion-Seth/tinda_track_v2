import 'package:flutter/foundation.dart' hide Category;

import '../models/category.dart';
import '../models/item.dart';
import '../repositories/item_repository.dart';

class InventoryProvider extends ChangeNotifier {
  final ItemRepository _repository;

  static const int pageSize = 50;
  List<Item> _items = [];
  List<Category> _categories = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _error;

  InventoryProvider(this._repository);

  List<Item> get items => List.unmodifiable(_items);
  List<Category> get categories => List.unmodifiable(_categories);
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;
  int get totalItems => _items.length;
  int get lowStockCount =>
      _items.where((i) => i.quantity <= i.lowStockThreshold).length;

  /// Resolves a category id to its display name (falls back to the raw id).
  String categoryName(String categoryId) {
    for (final category in _categories) {
      if (category.id == categoryId) return category.name;
    }
    return categoryId;
  }

  List<Item> search(String query) {
    if (query.trim().isEmpty) return items;
    final q = query.trim().toLowerCase();
    return _items
        .where(
          (i) =>
              i.name.toLowerCase().contains(q) ||
              (i.barcode ?? '').toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> refresh() async {
    _isLoading = true;
    _error = null;
    _hasMore = true;
    notifyListeners();

    try {
      final items = await _repository.getItemsPaged(
        limit: pageSize,
        offset: 0,
      );
      _hasMore = items.length >= pageSize;
      final categories = await _repository.getCategories();
      _items = items;
      _categories = categories;
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadNextPage() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextItems = await _repository.getItemsPaged(
        limit: pageSize,
        offset: _items.length,
      );
      if (nextItems.length < pageSize) {
        _hasMore = false;
      }
      _items.addAll(nextItems);
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<bool> addItem(Item item) async {
    try {
      await _repository.insertItem(item);
      await refresh();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateItem(Item item) async {
    try {
      await _repository.updateItem(item);
      await refresh();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Adds stock to any item (loaded in the current page or not) and logs the
  /// movement, both in one DB transaction. Returns the new quantity, or null
  /// on failure (see [error]).
  Future<int?> restock(
    String itemId,
    int addedQty, {
    String reason = 'Restock',
    double? costPerUnit,
    String? supplierName,
  }) async {
    if (addedQty <= 0) return null;
    try {
      final newQty = await _repository.restockItem(
        itemId: itemId,
        addedQty: addedQty,
        costPerUnit: costPerUnit,
        supplierName: supplierName,
        reason: reason,
      );
      // Patch the cached row in place so the list keeps its scroll position.
      final fresh = await _repository.getItemById(itemId);
      final index = _items.indexWhere((i) => i.id == itemId);
      if (fresh != null && index != -1) _items[index] = fresh;
      _error = null;
      notifyListeners();
      return newQty;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteItem(String itemId) async {
    try {
      await _repository.deleteItem(itemId);
      _items.removeWhere((i) => i.id == itemId);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> unpackTingi({
    required Item parentItem,
    required Item childItem,
    int boxCount = 1,
  }) async {
    try {
      await _repository.unpackTingiBox(
        parentItem: parentItem,
        childItem: childItem,
        boxCount: boxCount,
      );
      await refresh();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }
}
