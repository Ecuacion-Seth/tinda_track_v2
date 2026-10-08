import 'package:flutter/foundation.dart';

import '../models/transaction.dart';
import '../repositories/sales_repository.dart';

class TransactionsProvider extends ChangeNotifier {
  final SalesRepository _repository;

  List<TransactionSummary> _transactions = [];
  bool _isLoading = false;
  String? _error;

  TransactionsProvider(this._repository);

  List<TransactionSummary> get transactions =>
      List.unmodifiable(_transactions);
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> refresh() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _transactions = await _repository.getTransactions();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Soft-voids a receipt. Returns true on success; the caller is
  /// responsible for refreshing inventory so restored stock shows up.
  Future<bool> voidTransaction(String transactionId) async {
    final success = await _repository.voidTransaction(transactionId);
    if (success) await refresh();
    return success;
  }
}
