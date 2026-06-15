import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/product.dart';
import '../providers/app_providers.dart';
import '../services/pdf_service.dart';
import 'add_product_dialog.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _bgColor = Color(0xFFE2E8F0);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

String _fmtStock(double v) =>
    v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

// ── Category color palette ─────────────────────────────────────────────────────

({Color bg, Color fg}) _categoryColors(String category) {
  final c = category.toLowerCase();
  if (c.contains('beverage') || c.contains('drink') || c.contains('juice')) {
    return (bg: const Color(0xFFDBEAFE), fg: const Color(0xFF1D4ED8));
  }
  if (c.contains('canned') || c.contains('can')) {
    return (bg: const Color(0xFFFFEDD5), fg: const Color(0xFFEA580C));
  }
  if (c.contains('snack') || c.contains('chip') || c.contains('cookie')) {
    return (bg: const Color(0xFFF3E8FF), fg: const Color(0xFF7C3AED));
  }
  if (c.contains('condiment') || c.contains('sauce') || c.contains('spice')) {
    return (bg: const Color(0xFFFEE2E2), fg: const Color(0xFFDC2626));
  }
  if (c.contains('dairy') || c.contains('milk') || c.contains('cheese')) {
    return (bg: const Color(0xFFE0F2FE), fg: const Color(0xFF0284C7));
  }
  if (c.contains('pantry') || c.contains('staple')) {
    return (bg: const Color(0xFFFEF3C7), fg: const Color(0xFFD97706));
  }
  if (c.contains('personal') || c.contains('hygiene') || c.contains('care')) {
    return (bg: const Color(0xFFD1FAE5), fg: const Color(0xFF059669));
  }
  if (c.contains('household') || c.contains('clean')) {
    return (bg: const Color(0xFFFEF3C7), fg: const Color(0xFFD97706));
  }
  if (c.contains('bread') || c.contains('bakery') || c.contains('biscuit')) {
    return (bg: const Color(0xFFFFF7ED), fg: const Color(0xFFB45309));
  }
  if (c.contains('frozen') || c.contains('ice')) {
    return (bg: const Color(0xFFCFFAFE), fg: const Color(0xFF0891B2));
  }
  if (c.contains('rice') || c.contains('grain') || c.contains('noodle')) {
    return (bg: const Color(0xFFDCFCE7), fg: const Color(0xFF16A34A));
  }
  return (bg: const Color(0xFFF1F5F9), fg: const Color(0xFF475569));
}

// ════════════════════════════════════════════════════════════════════════════════
//  INVENTORY SCREEN
// ════════════════════════════════════════════════════════════════════════════════

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedCategory = 'All';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Open "Add / Edit Product" dialog ──────────────────────────────────────
  void _openAddProductDialog({Product? existing}) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => AddProductDialog(existing: existing),
    );
  }

  // ── Delete confirmation ────────────────────────────────────────────────────
  Future<void> _confirmDelete(Product p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Delete product?'),
        content: Text(
            'This will permanently remove "${p.name}" from inventory.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(productListProvider.notifier).delete(p.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productListProvider);

    return Container(
      color: _bgColor,
      padding: const EdgeInsets.all(24),
      child: productsAsync.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: _primaryGreen)),
        error: (e, _) =>
            Center(child: Text('Failed to load products: $e')),
        data: (allProducts) {
          // ── Stats ──────────────────────────────────────────────────
          final lowStockCount = allProducts
              .where((p) =>
                  p.trackStock &&
                  p.stock > 0 &&
                  p.stock <= p.lowStockAlert)
              .length;
          final outOfStockCount = allProducts
              .where((p) =>
                  p.trackStock &&
                  p.stock <= 0)
              .length;

          // ── Filter ────────────────────────────────────────────────
          final stockFilter = ref.watch(stockFilterProvider);
          // Inject demo rows when DB is empty so the table is never blank
          final demoProducts = [
            Product(
              id: -1,
              name: 'Coca-Cola 355ml',
              category: 'Beverages',
              barcode: '',
              costPrice: 32,
              sellingPrice: 45,
              stock: 40,
              unitType: UnitType.bottle,
              trackStock: true,
              lowStockAlert: 8,
            ),
            Product(
              id: -2,
              name: 'Sprite 355ml',
              category: 'Beverages',
              barcode: '',
              costPrice: 30,
              sellingPrice: 42,
              stock: 36,
              unitType: UnitType.bottle,
              trackStock: true,
              lowStockAlert: 8,
            ),
            Product(
              id: -3,
              name: 'Royal Tru-Orange 355ml',
              category: 'Beverages',
              barcode: '',
              costPrice: 29,
              sellingPrice: 40,
              stock: 24,
              unitType: UnitType.bottle,
              trackStock: true,
              lowStockAlert: 8,
            ),
            Product(
              id: -4,
              name: 'Wilkins Water 500ml',
              category: 'Beverages',
              barcode: '',
              costPrice: 18,
              sellingPrice: 25,
              stock: 10,
              unitType: UnitType.bottle,
              trackStock: true,
              lowStockAlert: 8,
            ),
            Product(
              id: -5,
              name: 'Ligo Sardines Tomato',
              category: 'Canned Goods',
              barcode: '',
              costPrice: 22,
              sellingPrice: 32,
              stock: 8,
              unitType: UnitType.piece,
              trackStock: true,
              lowStockAlert: 8,
            ),
          ];

          final sourceList =
              allProducts.isEmpty ? demoProducts : allProducts;

          final dynamicCategories = <String>['All'];
          final cats = sourceList
              .map((p) => p.category.trim().isEmpty ? 'Uncategorized' : p.category.trim())
              .toSet()
              .toList()
            ..sort();
          dynamicCategories.addAll(cats);

          final filtered = sourceList.where((p) {
            final cat = p.category.trim().isEmpty
                ? 'Uncategorized'
                : p.category.trim();
            if (_selectedCategory != 'All' && cat != _selectedCategory) {
              return false;
            }
            if (stockFilter == StockFilter.lowStock) {
              if (!p.trackStock || p.stock <= 0 || p.stock > p.lowStockAlert) return false;
            } else if (stockFilter == StockFilter.outOfStock) {
              if (!p.trackStock || p.stock > 0) return false;
            }
            if (_query.isNotEmpty) {
              final q = _query.toLowerCase();
              return p.name.toLowerCase().contains(q) ||
                  cat.toLowerCase().contains(q) ||
                  p.barcode.toLowerCase().contains(q);
            }
            return true;
          }).toList()
            ..sort((a, b) {
              final catA = (a.category.trim().isEmpty ? 'Uncategorized' : a.category).toLowerCase();
              final catB = (b.category.trim().isEmpty ? 'Uncategorized' : b.category).toLowerCase();
              final catCmp = catA.compareTo(catB);
              if (catCmp != 0) return catCmp;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
          return LayoutBuilder(builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 600;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ══════════════════════════════════════════════════════
                //  HEADER
                // ══════════════════════════════════════════════════════
                if (isNarrow)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Stock badges and Clear Filter for narrow screens
                      if (stockFilter != StockFilter.all) ...[
                        TextButton.icon(
                          onPressed: () => ref.read(stockFilterProvider.notifier).state = StockFilter.all,
                          icon: const Icon(Icons.clear, size: 16),
                          label: const Text('Clear Filter'),
                          style: TextButton.styleFrom(foregroundColor: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (lowStockCount > 0) ...[
                        InkWell(
                          onTap: () => ref.read(stockFilterProvider.notifier).state = StockFilter.lowStock,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3CD),
                              border: Border.all(color: const Color(0xFFFFC107)),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFE65100)),
                                const SizedBox(width: 6),
                                Text(
                                  '$lowStockCount low stock',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFE65100)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (outOfStockCount > 0) ...[
                        InkWell(
                          onTap: () => ref.read(stockFilterProvider.notifier).state = StockFilter.outOfStock,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE5E5),
                              border: Border.all(color: Colors.redAccent),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline_rounded, size: 16, color: Colors.redAccent),
                                const SizedBox(width: 6),
                                Text(
                                  '$outOfStockCount out of stock',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.redAccent),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _openAddProductDialog,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Product'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => PdfService.downloadInventoryReport(context, allProducts),
                          icon: const Icon(Icons.picture_as_pdf, size: 18),
                          label: const Text('Export to PDF'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _primaryGreen,
                            side: const BorderSide(color: _primaryGreen),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Inventory',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E293B),
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        '${allProducts.length} products total',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),

                  // Stock badges and Clear Filter
                  if (stockFilter != StockFilter.all) ...[
                    TextButton.icon(
                      onPressed: () => ref.read(stockFilterProvider.notifier).state = StockFilter.all,
                      icon: const Icon(Icons.clear, size: 16),
                      label: const Text('Clear Filter'),
                      style: TextButton.styleFrom(foregroundColor: Colors.grey.shade600),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (lowStockCount > 0) ...[
                    InkWell(
                      onTap: () => ref.read(stockFilterProvider.notifier).state = StockFilter.lowStock,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3CD),
                          border:
                              Border.all(color: const Color(0xFFFFC107)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                size: 16, color: Color(0xFFE65100)),
                            const SizedBox(width: 6),
                            Text(
                              '$lowStockCount low stock',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (outOfStockCount > 0) ...[
                    InkWell(
                      onTap: () => ref.read(stockFilterProvider.notifier).state = StockFilter.outOfStock,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE5E5),
                          border: Border.all(color: Colors.redAccent),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                size: 16, color: Colors.redAccent),
                            const SizedBox(width: 6),
                            Text(
                              '$outOfStockCount out of stock',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],

                  OutlinedButton.icon(
                    onPressed: () => PdfService.downloadInventoryReport(context, allProducts),
                    icon: const Icon(Icons.picture_as_pdf, size: 18),
                    label: const Text('Export to PDF'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryGreen,
                      side: const BorderSide(color: _primaryGreen),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Add Product button
                  ElevatedButton.icon(
                    onPressed: _openAddProductDialog,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Product'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ══════════════════════════════════════════════════════
              //  SEARCH + CATEGORY CHIPS
              // ══════════════════════════════════════════════════════
              if (isNarrow)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Search products...',
                          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                          prefixIcon: Icon(Icons.search, color: Colors.grey.shade400, size: 20),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.close, size: 16, color: Colors.grey.shade500),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 11),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _primaryGreen, width: 1.5)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 44,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: dynamicCategories.map((cat) {
                            final selected = cat == _selectedCategory;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => setState(() => _selectedCategory = cat),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: selected ? _primaryGreen : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: selected ? _primaryGreen : Colors.grey.shade300,
                                    ),
                                  ),
                                  child: Text(
                                    cat,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: selected ? Colors.white : Colors.grey.shade700,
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
                )
              else
                Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Search — takes up the bulk of the row
                  Expanded(
                    flex: 2,
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Search products...',
                          hintStyle: TextStyle(
                              color: Colors.grey.shade400, fontSize: 14),
                          prefixIcon: Icon(Icons.search,
                              color: Colors.grey.shade400, size: 20),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.close,
                                      size: 16,
                                      color: Colors.grey.shade500),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                                color: _primaryGreen, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Category chips — scrollable horizontal list
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 44,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: dynamicCategories.map((cat) {
                            final selected = cat == _selectedCategory;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => setState(
                                    () => _selectedCategory = cat),
                                child: AnimatedContainer(
                                  duration:
                                      const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? _primaryGreen
                                        : Colors.white,
                                    borderRadius:
                                        BorderRadius.circular(8),
                                    border: Border.all(
                                      color: selected
                                          ? _primaryGreen
                                          : Colors.grey.shade300,
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    cat,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: selected
                                          ? Colors.white
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ══════════════════════════════════════════════════════
              //  DATA TABLE / CARD LIST
              // ══════════════════════════════════════════════════════
              Expanded(
                child: isNarrow
                    ? (filtered.isEmpty
                        ? _buildEmptyState()
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (_, i) {
                              final p = filtered[i];
                              return _ProductCard(
                                product: p,
                                onEdit: () => _openAddProductDialog(existing: p),
                                onDelete: () => _confirmDelete(p),
                              );
                            },
                          ))
                    : Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Column(
                            children: [
                        // ── Table header ──────────────────────────
                        _TableHeader(),
                        Divider(
                            height: 1, color: Colors.grey.shade200),

                        // ── Table rows ────────────────────────────
                        Expanded(
                          child: filtered.isEmpty
                              ? _buildEmptyState()
                              : ListView.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    color: Colors.grey.shade100,
                                  ),
                                  itemBuilder: (_, i) {
                                    final p = filtered[i];
                                    return _ProductRow(
                                      product: p,
                                      onEdit: () =>
                                          _openAddProductDialog(
                                              existing: p),
                                      onDelete: () =>
                                          _confirmDelete(p),
                                    );
                                  },
                                ),
                        ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          );
        },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inventory_2_outlined,
              size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            _query.isNotEmpty || _selectedCategory != 'All'
                ? 'No products match your filter'
                : 'No products yet',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _query.isNotEmpty || _selectedCategory != 'All'
                ? 'Try a different search or category.'
                : 'Tap "+ Add Product" to add your first item.',
            style:
                TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TABLE HEADER
// ════════════════════════════════════════════════════════════════════════════════

class _TableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding:
          const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Row(
        children: [
          _HeaderCell('Product', flex: 4),
          _HeaderCell('Category', flex: 3),
          _HeaderCell('Cost', flex: 2),
          _HeaderCell('Price', flex: 2),
          _HeaderCell('Margin', flex: 2),
          _HeaderCell('Stock', flex: 2),
          _HeaderCell('Actions', flex: 2, center: true),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.label, {this.flex = 1, this.center = false});
  final String label;
  final int flex;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Text(
        label.toUpperCase(),
        textAlign: center ? TextAlign.center : TextAlign.left,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade500,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  PRODUCT ROW
// ════════════════════════════════════════════════════════════════════════════════

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.onEdit,
    required this.onDelete,
  });

  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cat =
        product.category.trim().isEmpty ? 'Other' : product.category.trim();
    final colors = _categoryColors(cat);

    // Margin = (price - cost) / price × 100
    final marginPct = product.sellingPrice > 0
        ? ((product.sellingPrice - product.costPrice) /
                product.sellingPrice *
                100)
            .round()
        : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Product name
          Expanded(
            flex: 4,
            child: Text(
              product.name,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1A1A2E),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Category pill
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.bg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  cat,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.fg,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),

          // Cost
          Expanded(
            flex: 2,
            child: Text(
              _peso.format(product.costPrice),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade500,
              ),
            ),
          ),

          // Price
          Expanded(
            flex: 2,
            child: Text(
              _peso.format(product.sellingPrice),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1A1A2E),
              ),
            ),
          ),

          // Margin
          Expanded(
            flex: 2,
            child: Text(
              '$marginPct%',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _primaryGreen,
              ),
            ),
          ),

          // Stock — threshold-aware colour coding
          //   currentStock <= threshold          → 🔴 Critical
          //   threshold < currentStock <= threshold+2 → 🟠 Warning
          //   currentStock > threshold+2          → ⚫ Normal
          Expanded(
            flex: 2,
            child: Builder(
              builder: (_) {
                final stock = product.stock;
                final threshold = product.lowStockAlert;
                final Color stockColor;
                if (stock <= threshold) {
                  stockColor = Colors.red.shade700;
                } else if (stock <= threshold + 2) {
                  stockColor = Colors.orange.shade700;
                } else {
                  stockColor = const Color(0xFF1A1A2E);
                }
                return Text(
                  '${_fmtStock(stock)} ${product.unitType.name}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: stockColor,
                  ),
                );
              },
            ),
          ),

          // Actions
          Expanded(
            flex: 2,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ActionIcon(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  onTap: onEdit,
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  color: Colors.red.shade600,
                  iconSize: 20,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  PRODUCT CARD (NARROW SCREEN)
// ════════════════════════════════════════════════════════════════════════════════

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onEdit,
    required this.onDelete,
  });

  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cat = product.category.trim().isEmpty ? 'Other' : product.category.trim();
    final colors = _categoryColors(cat);

    final marginPct = product.sellingPrice > 0
        ? ((product.sellingPrice - product.costPrice) / product.sellingPrice * 100).round()
        : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.bg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  cat.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: colors.fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cost',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _peso.format(product.costPrice),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Price',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _peso.format(product.sellingPrice),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _primaryGreen),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Margin',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '$marginPct%',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: marginPct > 20 ? _primaryGreen : (marginPct < 10 ? Colors.red : Colors.orange),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Colors.grey.shade100),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    product.trackStock ? Icons.inventory_2_outlined : Icons.all_inclusive,
                    size: 16,
                    color: product.trackStock && product.stock <= product.lowStockAlert
                        ? Colors.red
                        : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    product.trackStock ? '${_fmtStock(product.stock)} ${product.unitType.name}s' : 'Untracked',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: product.trackStock && product.stock <= product.lowStockAlert
                          ? Colors.red
                          : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(Icons.edit_outlined, color: Colors.grey.shade500, size: 20),
                    onPressed: onEdit,
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(Icons.delete_outline, color: Colors.red.shade400, size: 20),
                    onPressed: onDelete,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Action icon button ─────────────────────────────────────────────────────────

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: Colors.grey.shade500),
        ),
      ),
    );
  }
}
