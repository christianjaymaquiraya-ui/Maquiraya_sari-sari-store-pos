import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_database.dart';
import '../models/cart_item.dart';
import '../models/expense.dart';
import '../models/product.dart';
import '../models/sale_transaction.dart';

final databaseProvider = Provider<AppDatabase>((_) => AppDatabase.instance);

enum StockFilter { all, lowStock, outOfStock }

final stockFilterProvider = StateProvider<StockFilter>((ref) => StockFilter.all);

// ---------------- Products ----------------
class ProductListNotifier extends StateNotifier<AsyncValue<List<Product>>> {
  ProductListNotifier(this._db) : super(const AsyncValue.loading()) {
    refresh();
  }
  final AppDatabase _db;

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final list = await _db.fetchProducts();
      state = AsyncValue.data(list);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> save(Product p) async {
    await _db.upsertProduct(p);
    await refresh();
  }

  Future<void> delete(int id) async {
    await _db.deleteProduct(id);
    await refresh();
  }

  Product? findByBarcode(String barcode) {
    final list = state.valueOrNull;
    if (list == null) return null;
    for (final p in list) {
      if (p.barcode == barcode) return p;
    }
    return null;
  }
}

final productListProvider =
    StateNotifierProvider<ProductListNotifier, AsyncValue<List<Product>>>(
  (ref) => ProductListNotifier(ref.watch(databaseProvider)),
);

// ---------------- Cart ----------------
class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier(this._ref) : super(const []);
  final Ref _ref;

  double _discountAmount = 0.0;
  double get discountAmount => _discountAmount;

  void setDiscount(double amount) {
    _discountAmount = amount;
    // Trigger rebuild for listeners by re-assigning state.
    state = [...state];
  }

  void clearDiscount() => setDiscount(0.0);

  /// Returns [true] if the item was added, [false] if the stock limit was reached.
  bool add(Product product, {int qty = 1, PricingMode mode = PricingMode.retail}) {
    final idx = state.indexWhere(
      (c) => c.product.id == product.id && c.pricingMode == mode,
    );
    final currentQty = idx >= 0 ? state[idx].quantity : 0;
    final newQty = currentQty + qty;

    // Wholesale: each cart unit deducts piecesPerBox pieces from stock.
    if (mode == PricingMode.wholesale && product.hasWholesale) {
      if (newQty * product.piecesPerBox! > product.stock) return false;
    } else {
      if (newQty > product.stock) return false;
    }
    if (idx >= 0) {
      final updated = [...state];
      updated[idx] = updated[idx].copyWith(quantity: newQty);
      state = updated;
    } else {
      state = [...state, CartItem(product: product, quantity: qty, pricingMode: mode)];
    }
    return true;
  }

  void setQuantity(int productId, PricingMode mode, int qty) {
    if (qty <= 0) {
      remove(productId, mode);
      return;
    }
    state = [
      for (final c in state)
        if (c.product.id == productId && c.pricingMode == mode)
          c.copyWith(quantity: qty)
        else
          c,
    ];
  }

  /// Returns [true] if incremented, [false] if already at stock limit.
  bool increment(int productId, PricingMode mode) {
    final idx = state.indexWhere(
      (c) => c.product.id == productId && c.pricingMode == mode,
    );
    if (idx < 0) return false;
    final c = state[idx];
    final newQty = c.quantity + 1;

    // Wholesale-aware stock check.
    if (c.pricingMode == PricingMode.wholesale && c.product.hasWholesale) {
      if (newQty * c.product.piecesPerBox! > c.product.stock) return false;
    } else {
      if (newQty > c.product.stock) return false;
    }

    final updated = [...state];
    updated[idx] = c.copyWith(quantity: newQty);
    state = updated;
    return true;
  }

  void decrement(int productId, PricingMode mode) {
    final idx = state.indexWhere(
      (c) => c.product.id == productId && c.pricingMode == mode,
    );
    if (idx < 0) return;
    final current = state[idx];
    if (current.quantity <= 1) {
      remove(productId, mode);
    } else {
      final updated = [...state];
      updated[idx] = current.copyWith(quantity: current.quantity - 1);
      state = updated;
    }
  }

  void remove(int productId, PricingMode mode) {
    state = state
        .where((c) => !(c.product.id == productId && c.pricingMode == mode))
        .toList();
  }

  void clear() {
    _discountAmount = 0.0;
    state = const [];
  }

  double get subtotal => state.fold(0.0, (s, c) => s + c.subtotal);
  double get total {
    final t = subtotal - _discountAmount;
    return t < 0 ? 0 : t;
  }
  double get cogs => state.fold(0, (s, c) => s + c.costSubtotal);
  int get itemCount => state.fold(0, (s, c) => s + c.quantity);

  /// Returns the [SaleTransaction] for cash sales, or `null` for utang.
  Future<SaleTransaction?> checkout({
    String paymentType = 'Cash',
    String customerName = '',
    double? amountPaid,
    double discount = 0.0,
  }) async {
    if (state.isEmpty) {
      throw StateError('Cart is empty');
    }
    final db = _ref.read(databaseProvider);
    final lines = state
        .map((c) {
          // For wholesale: deduct all the individual pieces, price per piece.
          if (c.pricingMode == PricingMode.wholesale && c.product.hasWholesale) {
            final piecesDeducted = c.quantity * c.product.piecesPerBox!;
            return SaleLine(
              productId: c.product.id!,
              productName: c.product.name,
              quantity: piecesDeducted,
              sellingPrice: c.product.wholesalePrice! / c.product.piecesPerBox!,
              costPrice: c.product.costPrice,
            );
          }
          return SaleLine(
            productId: c.product.id!,
            productName: c.product.name,
            quantity: c.quantity,
            sellingPrice: c.product.sellingPrice,
            costPrice: c.product.costPrice,
          );
        })
        .toList();

    SaleTransaction? tx;

    if (paymentType == 'Utang') {
      // Record to utang_ledger only – NO entry in transactions table.
      await db.recordUtang(
        DateTime.now(),
        lines,
        customerName,
      );
    } else {
      // Normal cash sale – enters the transactions table.
      tx = await db.recordSale(
        timestamp: DateTime.now(),
        lines: lines,
        paymentType: paymentType,
        customerName: customerName,
        amountPaid: amountPaid,
        discount: discount,
      );
    }

    _discountAmount = 0.0;
    state = const [];
    // Refresh dependent caches.
    await _ref.read(productListProvider.notifier).refresh();
    _ref.invalidate(transactionsProvider);
    _ref.invalidate(unpaidUtangProvider);
    return tx;
  }
}

final cartProvider =
    StateNotifierProvider<CartNotifier, List<CartItem>>((ref) => CartNotifier(ref));

// ---------------- Transactions ----------------
final transactionsProvider =
    FutureProvider<List<SaleTransaction>>((ref) async {
  return ref.watch(databaseProvider).fetchTransactions();
});

// ---------------- Utang (Accounts Receivable) ----------------
final unpaidUtangProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(databaseProvider).fetchUnpaidUtang();
});

// ---------------- Expenses ----------------
class ExpensesNotifier extends StateNotifier<AsyncValue<List<Expense>>> {
  ExpensesNotifier(this._db) : super(const AsyncValue.loading()) {
    refresh();
  }
  final AppDatabase _db;

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      state = AsyncValue.data(await _db.fetchExpenses());
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> add(String description, double amount, {DateTime? timestamp}) async {
    await _db.addExpense(Expense(
      timestamp: timestamp ?? DateTime.now(),
      description: description,
      amount: amount,
    ));
    await refresh();
  }

  Future<void> delete(int id) async {
    await _db.deleteExpense(id);
    await refresh();
  }
}

final expensesProvider =
    StateNotifierProvider<ExpensesNotifier, AsyncValue<List<Expense>>>(
  (ref) => ExpensesNotifier(ref.watch(databaseProvider)),
);

// ---------------- Dashboard ----------------
class DashboardStats {
  final double totalSales;
  final double cogs;
  final double grossProfit;
  final double totalExpenses;
  final double netProfit;
  final int transactionCount;

  const DashboardStats({
    required this.totalSales,
    required this.cogs,
    required this.grossProfit,
    required this.totalExpenses,
    required this.netProfit,
    required this.transactionCount,
  });
}

final dashboardProvider = Provider<AsyncValue<DashboardStats>>((ref) {
  final tx = ref.watch(transactionsProvider);
  final exp = ref.watch(expensesProvider);
  if (tx.isLoading || exp.isLoading) return const AsyncValue.loading();
  if (tx.hasError) return AsyncValue.error(tx.error!, tx.stackTrace ?? StackTrace.current);
  if (exp.hasError) return AsyncValue.error(exp.error!, exp.stackTrace ?? StackTrace.current);
  final txs = tx.value ?? const [];
  final exps = exp.value ?? const [];
  final totalSales = txs.fold<double>(0, (s, t) => s + t.total);
  final cogs = txs.fold<double>(0, (s, t) => s + t.cogs);
  final totalExpenses = exps.fold<double>(0, (s, e) => s + e.amount);
  return AsyncValue.data(DashboardStats(
    totalSales: totalSales,
    cogs: cogs,
    grossProfit: totalSales - cogs,
    totalExpenses: totalExpenses,
    netProfit: (totalSales - cogs) - totalExpenses,
    transactionCount: txs.length,
  ));
});
