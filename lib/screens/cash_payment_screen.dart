import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/app_providers.dart';

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');

class CashPaymentScreen extends ConsumerStatefulWidget {
  const CashPaymentScreen({super.key, required this.grandTotal});

  final double grandTotal;

  @override
  ConsumerState<CashPaymentScreen> createState() => _CashPaymentScreenState();
}

class _CashPaymentScreenState extends ConsumerState<CashPaymentScreen> {
  late final TextEditingController _cashCtrl;
  final TextEditingController customerNameController = TextEditingController();
  bool _processing = false;

  /// Tracks the selected payment type: 'Cash' or 'Utang'.
  String paymentType = 'Cash';

  static const _quickAmounts = [20.0, 50.0, 100.0, 200.0, 500.0, 1000.0];

  @override
  void initState() {
    super.initState();
    _cashCtrl = TextEditingController(text: _fmt(widget.grandTotal));
    _cashCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    customerNameController.dispose();
    super.dispose();
  }

  // Format as integer when there's no fractional part, else 2-decimal.
  String _fmt(double v) {
    if (v == v.truncateToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  double get _cashReceived => double.tryParse(_cashCtrl.text) ?? 0.0;

  /// Change is always 0 for Utang (customer pays later).
  double get _change =>
      paymentType == 'Utang' ? 0.0 : max(0.0, _cashReceived - widget.grandTotal);

  void _addQuickCash(double amount) {
    final newValue = _cashReceived + amount;
    _cashCtrl.text = _fmt(newValue);
    _cashCtrl.selection =
        TextSelection.collapsed(offset: _cashCtrl.text.length);
  }

  Future<void> _confirm() async {
    // For Cash: ensure sufficient amount received.
    if (paymentType == 'Cash' && _cashReceived < widget.grandTotal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cash received is less than the total amount.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // For Utang: ensure a customer name is provided.
    if (paymentType == 'Utang' &&
        customerNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the customer name for Utang.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _processing = true);
    try {
      await ref.read(cartProvider.notifier).checkout(
            paymentType: paymentType,
            customerName: customerNameController.text.trim(),
          );
      if (!mounted) return;

      final message = paymentType == 'Utang'
          ? 'Utang recorded ✓   Customer: ${customerNameController.text.trim()}'
          : 'Sale recorded ✓   Change: ${_peso.format(_change)}';

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: Colors.green.shade700,
        duration: const Duration(seconds: 3),
      ));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Checkout failed: $e'),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUtang = paymentType == 'Utang';

    // Can charge when:
    //  - Cash: received >= total and not processing
    //  - Utang: customer name is filled and not processing
    final canCharge = !_processing &&
        (isUtang
            ? customerNameController.text.trim().isNotEmpty
            : _cashReceived >= widget.grandTotal);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.note_alt_outlined),
            tooltip: 'Add note',
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Scrollable content ─────────────────────────────────────────
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Grand Total row ────────────────────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Grand Total',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            _peso.format(widget.grandTotal),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),
                      const Divider(),
                      const SizedBox(height: 16),

                      // ── Payment Method Selector ────────────────────────
                      Text(
                        'PAYMENT METHOD',
                        textAlign: TextAlign.center,
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  letterSpacing: 1.4,
                                  color: scheme.onSurfaceVariant,
                                ),
                      ),
                      const SizedBox(height: 8),
                      _PaymentMethodSelector(
                        selected: paymentType,
                        onChanged: (value) {
                          setState(() {
                            paymentType = value;
                          });
                        },
                      ),

                      const SizedBox(height: 20),

                      // ── Utang: Customer Name field ─────────────────────
                      if (isUtang) ...[
                        TextField(
                          controller: customerNameController,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: 'Customer Name',
                            hintText: 'Enter customer name',
                            prefixIcon: const Icon(Icons.person_outline),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // ── Cash: Cash Received section ────────────────────
                      if (!isUtang) ...[
                        // "CASH RECEIVED" label
                        Text(
                          'CASH RECEIVED',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                letterSpacing: 1.4,
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 10),

                        // Large cash-received input
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '₱',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                                height: 1,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: TextField(
                                controller: _cashCtrl,
                                autofocus: true,
                                textAlign: TextAlign.center,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  // Allow only a valid positive decimal: digits + at most one dot
                                  TextInputFormatter.withFunction((old, newVal) {
                                    final text = newVal.text;
                                    if (text.isEmpty) {
                                      return newVal;
                                    }
                                    if (RegExp(r'^\d+\.?\d{0,2}$')
                                            .hasMatch(text) ||
                                        text == '.') {
                                      return newVal;
                                    }
                                    return old;
                                  }),
                                ],
                                style: TextStyle(
                                  fontSize: 56,
                                  fontWeight: FontWeight.w900,
                                  color: scheme.primary,
                                  letterSpacing: -1,
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding:
                                      EdgeInsets.symmetric(vertical: 4),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                      ],

                      // ── Change display ─────────────────────────────────
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: isUtang
                              ? scheme.surfaceContainer
                              : (_change > 0
                                  ? Colors.green.shade50
                                  : scheme.surfaceContainer),
                          borderRadius: BorderRadius.circular(16),
                          border: (!isUtang && _change > 0)
                              ? Border.all(color: Colors.green.shade200)
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Change',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Text(
                              _peso.format(_change),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: (!isUtang && _change > 0)
                                        ? Colors.green.shade700
                                        : scheme.onSurface,
                                  ),
                            ),
                          ],
                        ),
                      ),

                      // ── Quick Cash (only shown for Cash mode) ──────────
                      if (!isUtang) ...[
                        const SizedBox(height: 32),

                        Text(
                          'QUICK CASH',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    letterSpacing: 1.4,
                                    color: scheme.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 12),

                        // 2-row × 3-col pill-button grid
                        GridView.count(
                          crossAxisCount: 3,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.8,
                          children: _quickAmounts
                              .map(
                                (amt) => _QuickCashButton(
                                  amount: amt,
                                  onTap: () => _addQuickCash(amt),
                                ),
                              )
                              .toList(),
                        ),
                      ],

                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ── Sticky bottom bar ──────────────────────────────────────────
          _ConfirmBar(
            canCharge: canCharge,
            processing: _processing,
            isUtang: isUtang,
            onPressed: _confirm,
          ),
        ],
      ),
    );
  }
}

// ─── Payment Method Selector ──────────────────────────────────────────────────

class _PaymentMethodSelector extends StatelessWidget {
  const _PaymentMethodSelector({
    required this.selected,
    required this.onChanged,
  });

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: _MethodTile(
            label: 'Cash',
            icon: Icons.payments_outlined,
            isSelected: selected == 'Cash',
            onTap: () => onChanged('Cash'),
            scheme: scheme,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _MethodTile(
            label: 'Utang',
            icon: Icons.receipt_long_outlined,
            isSelected: selected == 'Utang',
            onTap: () => onChanged('Utang'),
            scheme: scheme,
          ),
        ),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    required this.scheme,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? scheme.primaryContainer : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(color: scheme.primary, width: 2)
              : Border.all(color: Colors.transparent, width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
              size: 26,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight:
                    isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Private helper widgets ───────────────────────────────────────────────────

class _QuickCashButton extends StatelessWidget {
  const _QuickCashButton({required this.amount, required this.onTap});

  final double amount;
  final VoidCallback onTap;

  String get _label =>
      '+₱${NumberFormat('#,###').format(amount.toInt())}';

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: Text(
        _label,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.canCharge,
    required this.processing,
    required this.isUtang,
    required this.onPressed,
  });

  final bool canCharge;
  final bool processing;
  final bool isUtang;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // Use an amber/orange tone for Utang to visually distinguish it from Cash.
    final activeColor =
        isUtang ? const Color(0xFFE65100) : const Color(0xFF2E7D32);

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: canCharge ? activeColor : Colors.grey.shade300,
            foregroundColor: canCharge ? Colors.white : Colors.grey.shade500,
            disabledBackgroundColor: Colors.grey.shade300,
            disabledForegroundColor: Colors.grey.shade500,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: canCharge ? onPressed : null,
          icon: processing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(isUtang
                  ? Icons.receipt_long_outlined
                  : Icons.payments_outlined),
          label: Text(
            processing
                ? 'Processing…'
                : (isUtang ? 'Record Utang' : 'Received by Cash'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
