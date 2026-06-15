import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:simple_barcode_scanner/simple_barcode_scanner.dart';

import '../models/cart_item.dart';
import '../models/product.dart';
import '../providers/app_providers.dart';
import 'receipt_dialog.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _bgColor = Color(0xFFE2E8F0);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

String _fmtStock(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// Returns a colour dot for a product category.
Color _categoryDot(String category) {
  final c = category.toLowerCase();
  if (c.contains('beverage') || c.contains('drink')) return Colors.blue;
  if (c.contains('canned')) return Colors.orange;
  if (c.contains('snack')) return Colors.purple;
  if (c.contains('condiment') || c.contains('sauce')) return Colors.red;
  if (c.contains('personal') || c.contains('hygiene')) return Colors.teal;
  if (c.contains('household') || c.contains('cleaning')) return Colors.brown;
  if (c.contains('bread') || c.contains('bakery')) return Colors.amber;
  if (c.contains('dairy') || c.contains('milk')) return Colors.lightBlue;
  if (c.contains('pantry') || c.contains('staple')) return Colors.orangeAccent;
  if (c.contains('frozen')) return Colors.cyan;
  if (c.contains('rice') || c.contains('grain')) return Colors.green;
  return Colors.blueGrey;
}

// ════════════════════════════════════════════════════════════════════════════════
//  POS SCREEN
// ════════════════════════════════════════════════════════════════════════════════

class POSScreen extends ConsumerStatefulWidget {
  const POSScreen({super.key});

  @override
  ConsumerState<POSScreen> createState() => _POSScreenState();
}

class _POSScreenState extends ConsumerState<POSScreen> {
  final _searchCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();
  final _customerNameCtrl = TextEditingController(); // ADDED FOR UTANG
  String _query = '';
  String _selectedCategory = 'All';
  int? _selectedCash; // tracks which quick-cash chip is active
  String _paymentType = 'Cash'; // tracks if Cash or Utang
  bool _isCartOpen = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _cashCtrl.dispose();
    _customerNameCtrl.dispose();
    super.dispose();
  }

  // ── Cart helpers ──────────────────────────────────────────────────────
  void _addToCart(Product p) {
    if (p.stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${p.name} is out of stock'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    // If product has wholesale pricing, ask the user which mode.
    if (p.hasWholesale) {
      _showPricingModeDialog(p);
      return;
    }

    // Default: retail
    _addWithMode(p, PricingMode.retail);
  }

  void _addWithMode(Product p, PricingMode mode) {
    final added = ref.read(cartProvider.notifier).add(p, mode: mode);
    if (!added) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Not enough stock! Only ${_fmtStock(p.stock)} pieces left.',
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showPricingModeDialog(Product p) {
    showDialog<PricingMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          p.name,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1A1A2E),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Select pricing mode:',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            // Retail option
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, PricingMode.retail),
                icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                label: Text(
                  'Retail  (${_peso.format(p.sellingPrice)} / pc)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primaryGreen,
                  side: const BorderSide(color: _primaryGreen),
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Wholesale option
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, PricingMode.wholesale),
                icon: const Icon(Icons.inventory_2_outlined, size: 20),
                label: Text(
                  'Wholesale  (${_peso.format(p.wholesalePrice!)} / box of ${p.piecesPerBox})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    ).then((mode) {
      if (mode != null) {
        _addWithMode(p, mode);
      }
    });
  }

  Future<void> _checkout(double total) async {
    double cash = 0;
    double change = 0;

    // Logic kapag Cash
    if (_paymentType == 'Cash') {
      final cashText = _cashCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '');
      cash = double.tryParse(cashText) ?? 0;

      if (cash < total) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Insufficient cash amount')),
        );
        return;
      }
      change = cash - total;
    } 
    // Logic kapag Utang
    else {
      if (_customerNameCtrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter customer name for Utang')),
        );
        return;
      }
    }

    // Capture cart snapshot BEFORE checkout clears it
    final cartSnapshot = List<CartItem>.from(ref.read(cartProvider));
    final discountSnapshot = ref.read(cartProvider.notifier).discountAmount;

    try {
      // Dito natin ipapasa yung Utang details sa database
      await ref.read(cartProvider.notifier).checkout(
        paymentType: _paymentType,
        customerName: _paymentType == 'Utang' ? _customerNameCtrl.text.trim() : '',
        amountPaid: cash,
        discount: discountSnapshot,
      );

      _cashCtrl.clear();
      _customerNameCtrl.clear();
      setState(() {
        _selectedCash = null;
        _paymentType = 'Cash'; // Reset back to Cash after successful transaction
        _isCartOpen = false;
      });

      if (mounted) {
        final txId = 'TXN-${DateTime.now().millisecondsSinceEpoch}';
        showDialog<void>(
          context: context,
          barrierColor: Colors.black54,
          builder: (_) => ReceiptDialog(
            cartItems: cartSnapshot,
            total: total,
            cash: cash, // If utang, this is 0
            change: change, // If utang, this is 0
            transactionId: txId,
            discount: discountSnapshot,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Checkout failed: $e')),
        );
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productListProvider);
    final cart = ref.watch(cartProvider);
    final cartNotifier = ref.read(cartProvider.notifier);
    final subtotal = cartNotifier.subtotal;
    final discount = cartNotifier.discountAmount;
    final total = cartNotifier.total;
    final itemCount = cart.fold<int>(0, (s, c) => s + c.quantity);

    // Collect unique categories from products
    final categories = <String>['All'];
    productsAsync.whenData((products) {
      final cats = products
          .map((p) => p.category)
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
      categories.addAll(cats);
    });

    return LayoutBuilder(builder: (context, constraints) {
      final isNarrow = constraints.maxWidth < 600;

      final productsArea = Container(
        color: _bgColor,
        child: Column(
          children: [
                // ── Search bar + Category chips ────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Search product...',
                          hintStyle: TextStyle(
                              color: Colors.grey.shade400, fontSize: 14),
                          prefixIcon:
                              Icon(Icons.search, color: Colors.grey.shade400),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_query.isNotEmpty)
                                IconButton(
                                  icon: Icon(Icons.close,
                                      size: 18, color: Colors.grey.shade500),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                              IconButton(
                                icon: const Icon(Icons.qr_code_scanner,
                                    color: _primaryGreen),
                                tooltip: 'Scan barcode',
                                onPressed: () async {
                                  final res = await SimpleBarcodeScanner
                                      .scanBarcode(
                                    context,
                                    lineColor: '#007953',
                                    cancelButtonText: 'Cancel',
                                    isShowFlashIcon: true,
                                  );
                                  if (res != null &&
                                      res != '-1' &&
                                      res.isNotEmpty) {
                                    final products = ref.read(productListProvider).valueOrNull ?? [];
                                    try {
                                      final matchedProduct = products.firstWhere((p) => p.barcode == res);
                                      _addToCart(matchedProduct);
                                      
                                      _searchCtrl.clear();
                                      setState(() => _query = '');
                                      
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Added ${matchedProduct.name} to cart')),
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Product not found')),
                                        );
                                      }
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                BorderSide(color: Colors.grey.shade300),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                                color: _primaryGreen, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Category chips
                      SizedBox(
                        height: 38,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: categories.map((cat) {
                              final selected = cat == _selectedCategory;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => setState(
                                      () => _selectedCategory = cat),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? _primaryGreen
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: selected
                                            ? _primaryGreen
                                            : Colors.grey.shade300,
                                      ),
                                    ),
                                    child: Text(
                                      cat,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: selected
                                            ? Colors.white
                                            : Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Product grid ─────────────────────────────────────
                Expanded(
                  child: productsAsync.when(
                    loading: () => const Center(
                        child:
                            CircularProgressIndicator(color: _primaryGreen)),
                    error: (e, _) => Center(child: Text('Error: $e')),
                    data: (products) {
                      final filtered = products.where((p) {
                        if (_selectedCategory != 'All' &&
                            p.category != _selectedCategory) {
                          return false;
                        }
                        if (_query.isNotEmpty) {
                          final q = _query.toLowerCase();
                          return p.name.toLowerCase().contains(q) ||
                              p.category.toLowerCase().contains(q) ||
                              p.barcode.toLowerCase().contains(q);
                        }
                        return true;
                      }).toList()
                        ..sort((a, b) {
                          final catCmp = a.category
                              .toLowerCase()
                              .compareTo(b.category.toLowerCase());
                          if (catCmp != 0) return catCmp;
                          return a.name
                              .toLowerCase()
                              .compareTo(b.name.toLowerCase());
                        });

                      if (filtered.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.inventory_2_outlined,
                                  size: 56, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              Text('No products found',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey.shade500,
                                  )),
                              const SizedBox(height: 4),
                              Text('Try a different search or category.',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade400)),
                            ],
                          ),
                        );
                      }

                      return LayoutBuilder(builder: (context, c) {
                        final cross =
                            isNarrow ? 2 : (c.maxWidth / 240).floor().clamp(2, 6);
                        return GridView.builder(
                          padding:
                              const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cross,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            childAspectRatio: isNarrow ? 2.2 : 2.6,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final p = filtered[i];
                            return _ProductCard(
                              product: p,
                              onTap: () => _addToCart(p),
                            );
                          },
                        );
                      });
                    },
                  ),
                ),
              ],
            ),
          );

      final cartPanel = Container(
        width: isNarrow ? double.infinity : 350,
        margin: isNarrow ? EdgeInsets.zero : const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: isNarrow 
            ? const BorderRadius.vertical(top: Radius.circular(20)) 
            : BorderRadius.circular(12),
          border: isNarrow ? null : Border.all(color: Colors.grey.shade200),
          boxShadow: isNarrow 
            ? const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, -2))] 
            : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          children: [
            // ── Header ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  const Icon(Icons.shopping_cart_outlined,
                      color: _primaryGreen, size: 24),
                  const SizedBox(width: 8),
                  const Text(
                    'Order',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const Spacer(),
                  if (itemCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _primaryGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$itemCount item${itemCount == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (cart.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () =>
                          ref.read(cartProvider.notifier).clear(),
                      child: Icon(Icons.delete_outline,
                          size: 20, color: Colors.grey.shade400),
                    ),
                  ],
                  if (isNarrow) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _isCartOpen = false),
                      child: Icon(Icons.close,
                          size: 24, color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            ),
              Divider(height: 1, color: Colors.grey.shade200),

              // ── Cart items or empty state ─────────────────
              Expanded(
                child: cart.isEmpty
                    ? SingleChildScrollView(
                        child: Center(child: _buildEmptyCart()),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        itemCount: cart.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final item = cart[i];
                          return _CartItemTile(
                            item: item,
                            onIncrement: () {
                              final ok = ref
                                  .read(cartProvider.notifier)
                                  .increment(item.product.id!, item.pricingMode);
                              if (!ok && mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Not enough stock! Only ${_fmtStock(item.product.stock)} pieces left.',
                                    ),
                                    backgroundColor: Colors.red.shade700,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                            onDecrement: () => ref
                                .read(cartProvider.notifier)
                                .decrement(item.product.id!, item.pricingMode),
                            onRemove: () => ref
                                .read(cartProvider.notifier)
                                .remove(item.product.id!, item.pricingMode),
                          );
                        },
                      ),
              ),

              // ── Footer: Total + Quick Cash + Button ────────────
              _buildFooter(cart, subtotal, discount, total),
            ],
          ),
        );

      if (isNarrow) {
        return Scaffold(
          backgroundColor: _bgColor,
          body: Stack(
            children: [
              productsArea,
              if (_isCartOpen) ...[
                GestureDetector(
                  onTap: () => setState(() => _isCartOpen = false),
                  child: Container(color: Colors.black54),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: 0.95,
                    child: cartPanel,
                  ),
                ),
              ],
            ],
          ),
          floatingActionButton: _isCartOpen
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => setState(() => _isCartOpen = true),
                  backgroundColor: _primaryGreen,
                  icon: const Icon(Icons.shopping_cart, color: Colors.white),
                  label: Text(
                    '$itemCount items',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: productsArea),
          cartPanel,
        ],
      );
    });
  }

  // ── Empty cart placeholder ─────────────────────────────────────────────
  Widget _buildEmptyCart() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.shopping_cart_outlined,
                size: 36, color: Colors.grey.shade300),
          ),
          const SizedBox(height: 12),
          Text(
            'Cart is empty',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a product to add',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade300),
          ),
        ],
      ),
    );
  }

  // ── Footer with total, quick cash, cash field, change row, checkout ─────
  Widget _buildFooter(List<CartItem> cart, double subtotal, double discount, double total) {
    final hasItems = cart.isNotEmpty;
    final isUtang = _paymentType == 'Utang';

    // Derive cash amount from selected chip OR typed field
    final cashText = _cashCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final cashEntered = double.tryParse(cashText) ?? 0;
    
    // Automatic 0.00 change kapag utang
    final change = isUtang ? 0.0 : (cashEntered - total);
    final hasChange = !isUtang && hasItems && cashEntered >= total && cashEntered > 0;

    const quickCashValues = [20, 50, 100, 200, 500, 1000];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Total & Payment Toggle ──────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    // Show strikethrough subtotal when discount active
                    if (discount > 0)
                      Text(
                        _peso.format(subtotal),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade400,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: Colors.grey.shade400,
                        ),
                      ),
                    Text(
                      _peso.format(total),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _paymentType = 'Cash'),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _paymentType == 'Cash' ? _primaryGreen : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _paymentType == 'Cash' ? _primaryGreen : Colors.grey.shade300,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Cash',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _paymentType == 'Cash' ? Colors.white : Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _paymentType = 'Utang'),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _paymentType == 'Utang' ? Colors.orange.shade500 : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _paymentType == 'Utang' ? Colors.orange.shade500 : Colors.grey.shade300,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Utang',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _paymentType == 'Utang' ? Colors.white : Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ── Discount row ─────────────────────────────────────────────
          if (discount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.discount_outlined, size: 16, color: Colors.red.shade600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Discount',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.red.shade700,
                      ),
                    ),
                  ),
                  Text(
                    '- ${_peso.format(discount)}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.red.shade700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => ref.read(cartProvider.notifier).clearDiscount(),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.red.shade100,
                      ),
                      alignment: Alignment.center,
                      child: Icon(Icons.close, size: 12, color: Colors.red.shade700),
                    ),
                  ),
                ],
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: hasItems ? () => _showDiscountDialog() : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.discount_outlined, size: 14, color: hasItems ? _primaryGreen : Colors.grey.shade400),
                      const SizedBox(width: 6),
                      Text(
                        'Add Discount',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasItems ? _primaryGreen : Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),

          if (_paymentType == 'Utang') ...[
            Text(
              'Customer Name',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 48,
              child: TextField(
                controller: _customerNameCtrl,
                enabled: hasItems,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Enter name (e.g. Aling Marites)',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                  prefixIcon: Icon(Icons.person_outline, size: 20, color: Colors.grey.shade500),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.orange.shade500, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Change',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  Text(
                    '₱0.00',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[

            // Quick Cash label
            Text(
              'Quick Cash',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 4),

            // 6-button grid (2 rows × 3 cols)
            Row(
              children: [20, 50, 100].map((amount) {
                final isSelected = hasItems && _selectedCash == amount;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                        right: amount == 100 ? 0 : 6),
                    child: GestureDetector(
                      onTap: hasItems
                          ? () {
                              setState(() => _selectedCash = amount);
                              _cashCtrl.text = amount.toString();
                            }
                          : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? _primaryGreen : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? _primaryGreen
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '₱$amount',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            Row(
              children: [200, 500, 1000].map((amount) {
                final isSelected = hasItems && _selectedCash == amount;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                        right: amount == 1000 ? 0 : 6),
                    child: GestureDetector(
                      onTap: hasItems
                          ? () {
                              setState(() => _selectedCash = amount);
                              _cashCtrl.text = amount.toString();
                            }
                          : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? _primaryGreen : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? _primaryGreen
                                : Colors.grey.shade300,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '₱$amount',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),

            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cash Received',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 44,
                        child: TextField(
                          controller: _cashCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                          enabled: hasItems,
                          onChanged: (_) {
                            final typed = _cashCtrl.text.trim();
                            final val = double.tryParse(typed);
                            setState(() {
                              _selectedCash = (val != null && quickCashValues.contains(val.toInt())) ? val.toInt() : null;
                            });
                          },
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1A1A2E)),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '0.00',
                            hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 16),
                            prefixIcon: Padding(
                              padding: const EdgeInsets.only(left: 12, right: 4, top: 10, bottom: 10),
                              child: Text('₱', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.grey.shade500)),
                            ),
                            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _primaryGreen, width: 1.5)),
                            disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade200)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Change',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: hasChange ? const Color(0xFFE8F5E9) : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: hasChange ? _primaryGreen.withValues(alpha: 0.3) : Colors.grey.shade200),
                        ),
                        child: Text(
                          hasChange ? _peso.format(change) : '₱0.00',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: hasChange ? _primaryGreen : Colors.grey.shade400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],

          // Removed Change row


          // ── Checkout button ─────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: hasItems ? () => _checkout(total) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryGreen,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade200,
                disabledForegroundColor: Colors.grey.shade500,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 0,
              ),
              child: Text(
                hasItems ? 'Checkout' : 'Add items to cart',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Discount dialog ─────────────────────────────────────────────────────────
  void _showDiscountDialog() {
    final discountCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.discount_outlined, color: _primaryGreen, size: 22),
              SizedBox(width: 8),
              Text(
                'Add Discount',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A1A2E),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the discount amount in PHP.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: discountCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                ],
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A1A2E),
                ),
                decoration: InputDecoration(
                  prefixText: '₱ ',
                  prefixStyle: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade500,
                  ),
                  hintText: '0.00',
                  hintStyle: TextStyle(color: Colors.grey.shade300),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade500,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final value = double.tryParse(discountCtrl.text) ?? 0;
                if (value > 0) {
                  ref.read(cartProvider.notifier).setDiscount(value);
                }
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              ),
              child: const Text(
                'Apply',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  PRODUCT CARD (wide rectangular — Figma spec)
// ════════════════════════════════════════════════════════════════════════════════

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});
  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.stock <= 0;
    final dotColor = _categoryDot(product.category);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: outOfStock ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        splashColor: _primaryGreen.withValues(alpha: 0.08),
        highlightColor: _primaryGreen.withValues(alpha: 0.04),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // ── Top: category dot + label + out-of-stock badge ────
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      product.category.isEmpty
                          ? 'Uncategorized'
                          : product.category,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (outOfStock)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Out',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                ],
              ),

              // ── Middle: product name ─────────────────────────────
              Text(
                product.name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: outOfStock
                      ? Colors.grey.shade400
                      : const Color(0xFF1A1A2E),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              // ── Bottom: price + stock ─────────────────────────────
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _peso.format(product.sellingPrice),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color:
                          outOfStock ? Colors.grey.shade400 : _primaryGreen,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    outOfStock
                        ? 'Out of stock'
                        : '${_fmtStock(product.stock)} ${product.unitType.name} left',
                    style: TextStyle(
                      fontSize: 11,
                      color: outOfStock
                          ? Colors.red.shade400
                          : Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  CART ITEM TILE
// ════════════════════════════════════════════════════════════════════════════════

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.item,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });
  final CartItem item;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isWholesale = item.pricingMode == PricingMode.wholesale;
    final atMax = isWholesale && item.product.hasWholesale
        ? (item.quantity + 1) * item.product.piecesPerBox! > item.product.stock
        : item.quantity >= item.product.stock;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100, // ← no border, light grey bg
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Left: Name + unit price ──────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.product.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A2E),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  isWholesale
                      ? '${_peso.format(item.product.wholesalePrice!)} / box of ${item.product.piecesPerBox}'
                      : '${_peso.format(item.product.sellingPrice)} each',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isWholesale ? Colors.orange.shade700 : _primaryGreen,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // ── Right: circular − qty + buttons + delete ─────────────
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Minus button
              _CircleQtyBtn(
                icon: Icons.remove,
                onTap: onDecrement,
              ),
              const SizedBox(width: 6),

              // Quantity
              SizedBox(
                width: 28,
                child: Text(
                  '${item.quantity}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Plus button
              _CircleQtyBtn(
                icon: Icons.add,
                onTap: atMax ? null : onIncrement,
                disabled: atMax,
              ),
              const SizedBox(width: 10),

              // Delete icon
              GestureDetector(
                onTap: onRemove,
                child: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Colors.grey.shade400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Circular quantity button ───────────────────────────────────────────────────

class _CircleQtyBtn extends StatelessWidget {
  const _CircleQtyBtn({
    required this.icon,
    required this.onTap,
    this.disabled = false,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: disabled ? Colors.grey.shade100 : Colors.grey.shade200,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 14,
          color: disabled ? Colors.grey.shade300 : const Color(0xFF1A1A2E),
        ),
      ),
    );
  }
}