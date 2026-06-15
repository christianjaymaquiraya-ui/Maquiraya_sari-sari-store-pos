import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:simple_barcode_scanner/simple_barcode_scanner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/product.dart';
import '../providers/app_providers.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);

// ── Fixed option lists ─────────────────────────────────────────────────────────

const _kCategories = [
  'Beverages',
  'Canned Goods',
  'Snacks',
  'Personal Care',
  'Condiments',
  'Dairy',
  'Bread & Pastries',
  'Household',
  'Pantry Staples',
  'Others',
];

const _kUnits = [
  'pcs',
  'sachet',
  'bottle',
  'can',
  'pack',
  'kg',
  'g',
  'L',
  'mL',
];

// ── UnitType mapping helper ────────────────────────────────────────────────────

UnitType _unitTypeFromLabel(String label) {
  switch (label) {
    case 'bottle':
      return UnitType.bottle;
    case 'sachet':
      return UnitType.sachet;
    case 'pack':
      return UnitType.pack;
    case 'kg':
      return UnitType.kilogram;
    case 'g':
      return UnitType.gram;
    case 'L':
      return UnitType.liter;
    case 'mL':
      return UnitType.milliliter;
    case 'can':
      return UnitType.box; // closest enum mapping
    default:
      return UnitType.piece; // 'pcs' and fallback
  }
}

String _unitLabelFromType(UnitType type) {
  switch (type) {
    case UnitType.bottle:
      return 'bottle';
    case UnitType.sachet:
      return 'sachet';
    case UnitType.pack:
      return 'pack';
    case UnitType.kilogram:
      return 'kg';
    case UnitType.gram:
      return 'g';
    case UnitType.liter:
      return 'L';
    case UnitType.milliliter:
      return 'mL';
    case UnitType.box:
      return 'can';
    default:
      return 'pcs';
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  ADD PRODUCT DIALOG
// ════════════════════════════════════════════════════════════════════════════════

class AddProductDialog extends ConsumerStatefulWidget {
  /// Pass an existing [Product] to open in Edit mode; leave null to Add.
  const AddProductDialog({super.key, this.existing});
  final Product? existing;

  @override
  ConsumerState<AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends ConsumerState<AddProductDialog> {
  final _formKey = GlobalKey<FormState>();

  // ── Controllers ───────────────────────────────────────────────────────
  final _nameCtrl = TextEditingController();
  final _sellingPriceCtrl = TextEditingController();
  final _costPriceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _lowStockCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _wholesalePriceCtrl = TextEditingController();
  final _piecesPerBoxCtrl = TextEditingController();

  // ── Dropdown state ────────────────────────────────────────────────────
  String _selectedUnit = 'pcs';
  String? _selectedCategory; // null = no selection yet
  bool _saving = false;

  // ── Is edit mode? ─────────────────────────────────────────────────────
  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _piecesPerBoxCtrl.addListener(() => setState(() {}));
    final p = widget.existing;
    if (p != null) {
      _nameCtrl.text = p.name;
      _sellingPriceCtrl.text = _fmt(p.sellingPrice);
      if (p.costPrice > 0) _costPriceCtrl.text = _fmt(p.costPrice);
      _stockCtrl.text = _fmt(p.stock);
      _lowStockCtrl.text = _fmt(p.lowStockAlert);
      if (p.barcode.isNotEmpty && !p.barcode.startsWith('item_')) {
        _barcodeCtrl.text = p.barcode;
      }
      _selectedUnit = _unitLabelFromType(p.unitType);
      if (p.wholesalePrice != null) _wholesalePriceCtrl.text = _fmt(p.wholesalePrice!);
      if (p.piecesPerBox != null) _piecesPerBoxCtrl.text = p.piecesPerBox.toString();
      _selectedCategory =
          _kCategories.contains(p.category) ? p.category : null;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _sellingPriceCtrl.dispose();
    _costPriceCtrl.dispose();
    _stockCtrl.dispose();
    _lowStockCtrl.dispose();
    _barcodeCtrl.dispose();
    _wholesalePriceCtrl.dispose();
    _piecesPerBoxCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ───────────────────────────────────────────────────────────
  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

  // ── Add by Box dialog ─────────────────────────────────────────────────
  void _showAddByBoxDialog() {
    final piecesPerBox = int.tryParse(_piecesPerBoxCtrl.text.trim()) ?? 0;
    if (piecesPerBox <= 0) return;

    final boxCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text(
          'Add Stock by Box',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Each box = $piecesPerBox pieces',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: boxCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'How many boxes?',
                hintText: 'e.g. 5',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF007953), width: 1.5),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            onPressed: () {
              final boxes = int.tryParse(boxCtrl.text.trim()) ?? 0;
              if (boxes > 0) {
                final currentStock = double.tryParse(_stockCtrl.text.trim()) ?? 0;
                final added = boxes * piecesPerBox;
                final newStock = currentStock + added;
                setState(() {
                  _stockCtrl.text = _fmt(newStock);
                });
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added $boxes box${boxes == 1 ? '' : 'es'} ($added pieces). New stock: ${_fmt(newStock)}'),
                    backgroundColor: const Color(0xFF007953),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF007953),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  // ── Save ──────────────────────────────────────────────────────────────
  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // ── Duplicate name check ─────────────────────────────────────────
    final newName = _nameCtrl.text.trim().toLowerCase();
    final existingProducts = ref.read(productListProvider).valueOrNull ?? [];
    final isDuplicate = existingProducts.any((p) {
      // When editing, skip the product we're editing
      if (_isEdit && p.id == widget.existing!.id) return false;
      return p.name.trim().toLowerCase() == newName;
    });
    if (isDuplicate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A product with this name already exists.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    final barcode = _barcodeCtrl.text.trim().isNotEmpty
        ? _barcodeCtrl.text.trim()
        : widget.existing?.barcode ??
            'item_${DateTime.now().millisecondsSinceEpoch}';

    final wholesalePrice = double.tryParse(_wholesalePriceCtrl.text.trim());
    final piecesPerBox = int.tryParse(_piecesPerBoxCtrl.text.trim());

    final product = Product(
      id: widget.existing?.id,
      barcode: barcode,
      name: _nameCtrl.text.trim(),
      category: _selectedCategory ?? '',
      costPrice: double.tryParse(_costPriceCtrl.text.trim()) ?? 0.0,
      sellingPrice: double.tryParse(_sellingPriceCtrl.text.trim()) ?? 0.0,
      stock: double.tryParse(_stockCtrl.text.trim()) ?? 0.0,
      unitType: _unitTypeFromLabel(_selectedUnit),
      lowStockAlert: double.tryParse(_lowStockCtrl.text.trim()) ?? 10.0,
      trackStock: true,
      wholesalePrice: wholesalePrice,
      piecesPerBox: piecesPerBox,
    );

    try {
      await ref.read(productListProvider.notifier).save(product);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save product: $e')),
        );
        setState(() => _saving = false);
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ══════════════════════════════════════════════════════
                //  HEADER
                // ══════════════════════════════════════════════════════
                Row(
                  children: [
                    Text(
                      _isEdit ? 'Edit Product' : 'Add New Product',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.pop(context),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.close,
                              color: Colors.grey.shade500, size: 22),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ══════════════════════════════════════════════════════
                //  ROW 1 – Product Name
                // ══════════════════════════════════════════════════════
                _FieldLabel('Product Name *'),
                const SizedBox(height: 6),
                _buildTextFormField(
                  controller: _nameCtrl,
                  hint: 'e.g. Coca-Cola 355ml',
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Product name is required' : null,
                ),
                const SizedBox(height: 12),

                // ══════════════════════════════════════════════════════
                //  ROW 2 – Selling Price | Cost Price
                // ══════════════════════════════════════════════════════
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Selling Price (₱) *'),
                          const SizedBox(height: 6),
                          _buildTextFormField(
                            controller: _sellingPriceCtrl,
                            hint: '0.00',
                            keyboard: const TextInputType.numberWithOptions(
                                decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[\d.]')),
                            ],
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Required';
                              }
                              if (double.tryParse(v.trim()) == null) {
                                return 'Invalid number';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Cost Price (₱)'),
                          const SizedBox(height: 6),
                          _buildTextFormField(
                            controller: _costPriceCtrl,
                            hint: '0.00',
                            keyboard: const TextInputType.numberWithOptions(
                                decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[\d.]')),
                            ],
                            validator: (v) {
                              if (v != null &&
                                  v.trim().isNotEmpty &&
                                  double.tryParse(v.trim()) == null) {
                                return 'Invalid number';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ══════════════════════════════════════════════════════
                //  ROW 2b – Wholesale Price | Pieces per Box
                // ══════════════════════════════════════════════════════
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Wholesale Price (Optional)'),
                          const SizedBox(height: 6),
                          _buildTextFormField(
                            controller: _wholesalePriceCtrl,
                            hint: '0.00',
                            keyboard: const TextInputType.numberWithOptions(
                                decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[\d.]')),
                            ],
                            validator: (v) {
                              if (v != null &&
                                  v.trim().isNotEmpty &&
                                  double.tryParse(v.trim()) == null) {
                                return 'Invalid number';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Pieces per Box (Optional)'),
                          const SizedBox(height: 6),
                          _buildTextFormField(
                            controller: _piecesPerBoxCtrl,
                            hint: 'e.g. 24',
                            keyboard: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            validator: (v) {
                              if (v != null &&
                                  v.trim().isNotEmpty &&
                                  int.tryParse(v.trim()) == null) {
                                return 'Invalid number';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ══════════════════════════════════════════════════════
                //  ROW 3 – Category | Barcode
                // ══════════════════════════════════════════════════════
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Category'),
                          const SizedBox(height: 6),
                          _buildDropdown<String>(
                            value: _selectedCategory,
                            hint: 'Select a category',
                            items: _kCategories,
                            itemLabel: (c) => c,
                            onChanged: (v) => setState(() => _selectedCategory = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Barcode (optional)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _barcodeCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[\d\-]')),
                            ],
                            style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
                            decoration: InputDecoration(
                              hintText: 'Scan or type...',
                              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                              prefixIcon: IconButton(
                                icon: const Icon(Icons.qr_code_scanner, color: Colors.green),
                                tooltip: 'Scan barcode',
                                onPressed: () async {
                                  final res = await SimpleBarcodeScanner.scanBarcode(
                                    context,
                                    lineColor: '#007953',
                                    cancelButtonText: 'Cancel',
                                    isShowFlashIcon: true,
                                  );
                                  if (res != null && res != '-1' && res.isNotEmpty) {
                                    setState(() {
                                      _barcodeCtrl.text = res;
                                    });
                                  }
                                },
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: Colors.grey.shade300),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
                              ),
                              errorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Colors.redAccent, width: 1),
                              ),
                              focusedErrorBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ══════════════════════════════════════════════════════
                //  ROW 4 – Stock | Unit | Low Stock Alert
                // ══════════════════════════════════════════════════════
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Stock'),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: _buildTextFormField(
                                  controller: _stockCtrl,
                                  hint: '0',
                                  keyboard: const TextInputType.numberWithOptions(
                                      decimal: true),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                        RegExp(r'[\d.]')),
                                  ],
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return null; // defaults to 0
                                    }
                                    if (double.tryParse(v.trim()) == null) {
                                      return 'Invalid';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                              SizedBox(
                                height: 42,
                                child: Tooltip(
                                  message: 'Add stock by box',
                                  child: ElevatedButton.icon(
                                    onPressed: (int.tryParse(_piecesPerBoxCtrl.text.trim()) ?? 0) > 0
                                        ? () => _showAddByBoxDialog()
                                        : null,
                                    icon: const Icon(Icons.add_box_outlined, size: 16),
                                    label: const Text('Box', style: TextStyle(fontSize: 12)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF007953),
                                      foregroundColor: Colors.white,
                                      disabledBackgroundColor: Colors.grey.shade200,
                                      disabledForegroundColor: Colors.grey.shade400,
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      elevation: 0,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Unit'),
                          const SizedBox(height: 6),
                          _buildDropdown<String>(
                            value: _selectedUnit,
                            items: _kUnits,
                            itemLabel: (u) => u,
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedUnit = v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FieldLabel('Low Stock Alert'),
                          const SizedBox(height: 6),
                          _buildTextFormField(
                            controller: _lowStockCtrl,
                            hint: '10',
                            keyboard: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                            ],
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return null; // defaults to 10
                              if (double.tryParse(v.trim()) == null) return 'Invalid';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),



                // ══════════════════════════════════════════════════════
                //  FOOTER BUTTONS
                // ══════════════════════════════════════════════════════
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _saving ? null : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.grey.shade600,
                          side: BorderSide(color: Colors.grey.shade400),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryGreen,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey.shade200,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isEdit ? 'Save Changes' : 'Add Product',
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Input builders ────────────────────────────────────────────────────

  /// Consistent text form field: no leading icon, grey outline, green focus.
  Widget _buildTextFormField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboard,
    TextCapitalization textCapitalization = TextCapitalization.none,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
    );
  }

  /// Consistent dropdown: same border style as text fields, no leading icon.
  Widget _buildDropdown<T>({
    required T? value,
    required List<T> items,
    required String Function(T) itemLabel,
    required ValueChanged<T?> onChanged,
    String? hint,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      hint: hint != null
          ? Text(hint,
              style: TextStyle(color: Colors.grey.shade400, fontSize: 14))
          : null,
      icon: Icon(Icons.keyboard_arrow_down_rounded,
          color: Colors.grey.shade500, size: 20),
      style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
      dropdownColor: Colors.white,
      borderRadius: BorderRadius.circular(8),
      decoration: InputDecoration(
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
      items: items
          .map(
            (item) => DropdownMenuItem<T>(
              value: item,
              child: Text(itemLabel(item),
                  style: const TextStyle(fontSize: 14)),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}

// ── Field label widget ─────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Color(0xFF374151),
      ),
    );
  }
}
