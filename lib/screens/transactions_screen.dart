
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/sale_transaction.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../providers/app_providers.dart';
import '../services/pdf_service.dart';
import 'receipt_dialog.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _bgColor = Color(0xFFE2E8F0);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
final _dateFmt = DateFormat('MMM d, yyyy');
final _timeFmt = DateFormat('h:mm a');
final _rangeFmt = DateFormat('MM/dd/yyyy');

// ── Date-range filter options ──────────────────────────────────────────────────

enum _DateRange { today, sevenDays, thirtyDays, ninetyDays, allTime }

extension _DateRangeLabel on _DateRange {
  String get label {
    switch (this) {
      case _DateRange.today:
        return 'Today';
      case _DateRange.sevenDays:
        return '7 Days';
      case _DateRange.thirtyDays:
        return '30 Days';
      case _DateRange.ninetyDays:
        return '90 Days';
      case _DateRange.allTime:
        return 'All Time';
    }
  }

  /// Returns the earliest [DateTime] included in this range.
  DateTime? get start {
    final now = DateTime.now();
    switch (this) {
      case _DateRange.today:
        return DateTime(now.year, now.month, now.day);
      case _DateRange.sevenDays:
        return now.subtract(const Duration(days: 6));
      case _DateRange.thirtyDays:
        return now.subtract(const Duration(days: 29));
      case _DateRange.ninetyDays:
        return now.subtract(const Duration(days: 89));
      case _DateRange.allTime:
        return null;
    }
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TRANSACTIONS SCREEN
// ════════════════════════════════════════════════════════════════════════════════

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  // ── Filter state ──────────────────────────────────────────────────────
  _DateRange _range = _DateRange.today;
  DateTimeRange? _customRange;
  final _searchCtrl = TextEditingController();
  String _query = '';

  // ── Expanded row tracking ─────────────────────────────────────────────
  int? _expandedId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Custom date-range picker ──────────────────────────────────────────
  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 6)),
            end: DateTime.now(),
          ),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: _primaryGreen,
                onPrimary: Colors.white,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _customRange = picked;
        _range = _DateRange.allTime;
      });
    }
  }

  // ── Filtering ─────────────────────────────────────────────────────────
  List<SaleTransaction> _applyFilters(List<SaleTransaction> all) {
    DateTime? rangeStart;
    DateTime? rangeEnd;

    if (_customRange != null) {
      rangeStart = _customRange!.start;
      rangeEnd = _customRange!.end.add(const Duration(days: 1));
    } else {
      rangeStart = _range.start;
      rangeEnd = null;
    }

    return all.where((tx) {
      if (rangeStart != null && tx.timestamp.isBefore(rangeStart)) {
        return false;
      }
      if (rangeEnd != null && tx.timestamp.isAfter(rangeEnd)) {
        return false;
      }
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final idMatch = 'txn-${tx.id}'.contains(q);
        final nameMatch =
            tx.lines.any((l) => l.productName.toLowerCase().contains(q));
        return idMatch || nameMatch;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final txAsync = ref.watch(transactionsProvider);

    return Container(
      color: _bgColor,
      padding: const EdgeInsets.all(24),
      child: txAsync.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(color: _primaryGreen)),
        error: (e, _) => Center(child: Text('Error loading transactions: $e')),
        data: (all) {
          final filtered = _applyFilters(all);

          // ── Aggregate stats ───────────────────────────────────────
          final totalTx = filtered.length;
          final totalItems = filtered.fold<int>(
              0, (s, t) => s + t.lines.fold(0, (a, l) => a + l.quantity));
          final totalRevenue =
              filtered.fold<double>(0, (s, t) => s + t.total);
          final totalProfit =
              filtered.fold<double>(0, (s, t) => s + t.grossProfit);

          return LayoutBuilder(builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 600;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                // ══════════════════════════════════════════════════════
                //  DATE FILTERS ROW
                // ══════════════════════════════════════════════════════
                if (isNarrow)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _DateRange.values.map((r) {
                        final selected = _customRange == null && r == _range;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _range = r;
                              _customRange = null;
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: selected ? _primaryGreen : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Text(
                                r.label,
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
                  )
                else
                  Row(
                children: [
                  // ── Preset date-range pills ─────────────────────
                  ..._DateRange.values.map((r) {
                    final selected = _customRange == null && r == _range;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _range = r;
                          _customRange = null;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            // selected = solid green, unselected = grey.shade200 (no border)
                            color: selected
                                ? _primaryGreen
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text(
                            r.label,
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
                  }),

                  const Spacer(),

                  // ── Date range picker: icon + start box + "to" + end box ─
                  GestureDetector(
                    onTap: _pickCustomRange,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 20,
                          color: Colors.grey.shade500,
                        ),
                        const SizedBox(width: 12),
                        // Start date box
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Text(
                            _customRange != null
                                ? _rangeFmt.format(_customRange!.start)
                                : _rangeFmt.format(_range.start ??
                                    DateTime.now()
                                        .subtract(const Duration(days: 29))),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'to',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // End date box
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Text(
                            _rangeFmt.format(
                                _customRange?.end ?? DateTime.now()),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ══════════════════════════════════════════════════════
              //  SEARCH + PDF BUTTON ROW
              // ══════════════════════════════════════════════════════
              if (isNarrow)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
                        decoration: InputDecoration(
                          hintText: 'Search by transaction ID or product name...',
                          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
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
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: filtered.isEmpty ? null : () => PdfService.downloadLedgerReport(context, filtered, dateRangeLabel: _range == _DateRange.allTime && _customRange != null ? '${_rangeFmt.format(_customRange!.start)} - ${_rangeFmt.format(_customRange!.end)}' : _range.label),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18, color: Colors.white),
                      label: const Text(
                        'Download PDF',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade300,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey.shade100,
                        disabledForegroundColor: Colors.grey.shade400,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                )
              else
                Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(
                            fontSize: 14, color: Color(0xFF1A1A2E)),
                        decoration: InputDecoration(
                          hintText:
                              'Search by transaction ID or product name...',
                          hintStyle: TextStyle(
                              color: Colors.grey.shade400, fontSize: 13),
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
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                BorderSide(color: Colors.grey.shade300),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                                color: _primaryGreen, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Download PDF - Green
                  ElevatedButton.icon(
                    onPressed: filtered.isEmpty ? null : () => PdfService.downloadLedgerReport(context, filtered, dateRangeLabel: _range == _DateRange.allTime && _customRange != null ? '${_rangeFmt.format(_customRange!.start)} - ${_rangeFmt.format(_customRange!.end)}' : _range.label),
                    icon: const Icon(Icons.picture_as_pdf_outlined,
                        size: 18, color: Colors.white),
                    label: const Text(
                      'Download PDF',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey.shade300,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade100,
                      disabledForegroundColor: Colors.grey.shade400,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),

              // ══════════════════════════════════════════════════════
              //  SUMMARY CARDS
              // ══════════════════════════════════════════════════════
              if (isNarrow)
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: (constraints.maxWidth - 48 - 16) / 2,
                      child: _SummaryCard(
                        label: 'Transactions',
                        value: '$totalTx',
                        bgColor: const Color(0xFFEFF6FF),
                        borderColor: const Color(0xFFBFDBFE),
                        valueColor: const Color(0xFF1D4ED8),
                        labelColor: const Color(0xFF1D4ED8),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 48 - 16) / 2,
                      child: _SummaryCard(
                        label: 'Items Sold',
                        value: '$totalItems',
                        bgColor: const Color(0xFFF5F3FF),
                        borderColor: const Color(0xFFDDD6FE),
                        valueColor: const Color(0xFF6D28D9),
                        labelColor: const Color(0xFF6D28D9),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 48 - 16) / 2,
                      child: _SummaryCard(
                        label: 'Revenue',
                        value: _peso.format(totalRevenue),
                        bgColor: const Color(0xFFF0FDF4),
                        borderColor: const Color(0xFFBBF7D0),
                        valueColor: const Color(0xFF15803D),
                        labelColor: const Color(0xFF15803D),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 48 - 16) / 2,
                      child: _SummaryCard(
                        label: 'Gross Profit',
                        value: _peso.format(totalProfit),
                        bgColor: const Color(0xFFF0FDFA),
                        borderColor: const Color(0xFF99F6E4),
                        valueColor: const Color(0xFF0F766E),
                        labelColor: const Color(0xFF0F766E),
                      ),
                    ),
                  ],
                )
              else
                Row(
                children: [
                  _SummaryCard(
                    label: 'Transactions',
                    value: '$totalTx',
                    bgColor: const Color(0xFFEFF6FF),
                    borderColor: const Color(0xFFBFDBFE),
                    valueColor: const Color(0xFF1D4ED8),
                    labelColor: const Color(0xFF1D4ED8),
                  ),
                  const SizedBox(width: 16),
                  _SummaryCard(
                    label: 'Items Sold',
                    value: '$totalItems',
                    bgColor: const Color(0xFFF5F3FF),
                    borderColor: const Color(0xFFDDD6FE),
                    valueColor: const Color(0xFF6D28D9),
                    labelColor: const Color(0xFF6D28D9),
                  ),
                  const SizedBox(width: 16),
                  _SummaryCard(
                    label: 'Revenue',
                    value: _peso.format(totalRevenue),
                    bgColor: const Color(0xFFF0FDF4),
                    borderColor: const Color(0xFFBBF7D0),
                    valueColor: const Color(0xFF15803D),
                    labelColor: const Color(0xFF15803D),
                  ),
                  const SizedBox(width: 16),
                  _SummaryCard(
                    label: 'Gross Profit',
                    value: _peso.format(totalProfit),
                    bgColor: const Color(0xFFF0FDFA),
                    borderColor: const Color(0xFF99F6E4),
                    valueColor: const Color(0xFF0F766E),
                    labelColor: const Color(0xFF0F766E),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ══════════════════════════════════════════════════════
              //  TRANSACTIONS TABLE / CARD LIST
              // ══════════════════════════════════════════════════════
              Expanded(
                child: isNarrow
                    ? (filtered.isEmpty
                        ? _buildEmptyState()
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (_, i) {
                              final tx = filtered[i];
                              return _TxCard(
                                tx: tx,
                                onTap: () {
                                  final items = tx.lines.map((l) => CartItem(
                                    product: Product(
                                      id: l.productId,
                                      name: l.productName,
                                      category: '',
                                      barcode: '',
                                      costPrice: l.cogs / l.quantity,
                                      sellingPrice: l.revenue / l.quantity,
                                      stock: 0,
                                      unitType: UnitType.piece,
                                      trackStock: false,
                                      lowStockAlert: 0,
                                    ),
                                    quantity: l.quantity,
                                  )).toList();

                                  showDialog<void>(
                                    context: context,
                                    builder: (_) => ReceiptDialog(
                                      cartItems: items,
                                      total: tx.total,
                                      cash: tx.amountPaid,
                                      change: tx.change,
                                      transactionId: 'TXN-${tx.id}',
                                      discount: tx.discount,
                                      onVoidSuccess: () {
                                        ref.invalidate(transactionsProvider);
                                        ref.read(productListProvider.notifier).refresh();
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  );
                                },
                              );
                            },
                          ))
                    : Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: filtered.isEmpty
                        ? _buildEmptyState()
                        : Column(
                      children: [
                        // ── Table header ─────────────────────────
                        _TxTableHeader(),
                        Divider(height: 1, color: Colors.grey.shade200),

                        // ── Table body ───────────────────────────
                        Expanded(
                          child: ListView.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    color: Colors.grey.shade100,
                                  ),
                                  itemBuilder: (_, i) {
                                    final tx = filtered[i];
                                    return _TxRow(
                                      tx: tx,
                                      isExpanded: _expandedId == tx.id,
                                      onToggle: () => setState(() {
                                        _expandedId = _expandedId == tx.id
                                            ? null
                                            : tx.id;
                                      }),
                                      onVoidSuccess: () {
                                        ref.invalidate(transactionsProvider);
                                        ref.read(productListProvider.notifier).refresh();
                                        if (mounted) setState(() {});
                                      },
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
          Icon(Icons.receipt_long_outlined,
              size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            'No transactions found',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Try adjusting the date range or search term',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  SUMMARY CARD
// ════════════════════════════════════════════════════════════════════════════════

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.bgColor,
    required this.borderColor,
    required this.valueColor,
    this.labelColor,
  });

  final String label;
  final String value;
  final Color bgColor;
  final Color borderColor;
  final Color valueColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: labelColor ?? Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TABLE HEADER
// ════════════════════════════════════════════════════════════════════════════════

class _TxTableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          _TxHeaderCell('Transaction ID', flex: 3),
          _TxHeaderCell('Date & Time', flex: 3),
          _TxHeaderCell('Items', flex: 1),
          _TxHeaderCell('COGS', flex: 2),
          _TxHeaderCell('Revenue', flex: 2),
          _TxHeaderCell('Gross Profit', flex: 2),
          const SizedBox(width: 40),
        ],
      ),
    );
  }
}

class _TxHeaderCell extends StatelessWidget {
  const _TxHeaderCell(this.label, {this.flex = 1});
  final String label;
  final int flex;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Text(
        label.toUpperCase(),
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
//  TRANSACTION ROW (collapsible)
// ════════════════════════════════════════════════════════════════════════════════

class _TxRow extends StatelessWidget {
  const _TxRow({
    required this.tx,
    required this.isExpanded,
    required this.onToggle,
    required this.onVoidSuccess,
  });

  final SaleTransaction tx;
  final bool isExpanded;
  final VoidCallback onToggle;
  final VoidCallback onVoidSuccess;

  @override
  Widget build(BuildContext context) {
    final totalItems = tx.lines.fold<int>(0, (s, l) => s + l.quantity);
    final profit = tx.grossProfit;
    final profitIsPositive = profit >= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Main row ─────────────────────────────────────────────────
        InkWell(
          onTap: () {
            showDialog(
              context: context,
              builder: (context) {
                // Reconstruct dummy CartItems from SaleLines for the receipt
                final items = tx.lines.map((l) => CartItem(
                  product: Product(
                    id: l.productId,
                    name: l.productName,
                    category: '',
                    barcode: '',
                    costPrice: l.cogs / l.quantity,
                    sellingPrice: l.revenue / l.quantity,
                    stock: 0,
                    unitType: UnitType.piece,
                    trackStock: false,
                    lowStockAlert: 0,
                  ),
                  quantity: l.quantity,
                )).toList();

                return ReceiptDialog(
                  cartItems: items,
                  total: tx.total,
                  cash: tx.amountPaid,
                  change: tx.change,
                  transactionId: 'TXN-${tx.id}',
                  discount: tx.discount,
                  onVoidSuccess: onVoidSuccess,
                );
              },
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                // Transaction ID
                Expanded(
                  flex: 3,
                  child: Text(
                    'TXN-${tx.id}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A2E),
                      fontFamily: 'monospace',
                    ),
                  ),
                ),

                // Date & Time
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _dateFmt.format(tx.timestamp),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1A1A2E),
                        ),
                      ),
                      Text(
                        _timeFmt.format(tx.timestamp),
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),

                // Items
                Expanded(
                  flex: 1,
                  child: Text(
                    '$totalItems',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                ),

                // COGS
                Expanded(
                  flex: 2,
                  child: Text(
                    _peso.format(tx.cogs),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.orange.shade700,
                    ),
                  ),
                ),

                // Revenue
                Expanded(
                  flex: 2,
                  child: Text(
                    _peso.format(tx.total),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                ),

                // Gross Profit
                Expanded(
                  flex: 2,
                  child: Text(
                    '${profitIsPositive ? '+' : ''}${_peso.format(profit)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: profitIsPositive
                          ? const Color(0xFF15803D)
                          : Colors.red.shade600,
                    ),
                  ),
                ),

                // Expand toggle
                AnimatedRotation(
                  duration: const Duration(milliseconds: 200),
                  turns: isExpanded ? 0.5 : 0,
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: Colors.grey.shade400,
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Expanded detail panel ─────────────────────────────────────
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          crossFadeState: isExpanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: _TxDetail(tx: tx),
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TRANSACTION DETAIL PANEL (expanded)
// ════════════════════════════════════════════════════════════════════════════════

class _TxDetail extends StatelessWidget {
  const _TxDetail({required this.tx});
  final SaleTransaction tx;

  @override
  Widget build(BuildContext context) {
    final totalItems = tx.lines.fold<int>(0, (s, l) => s + l.quantity);

    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.fromLTRB(40, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 12),

          // ── "Items purchased" label ───────────────────────────────
          Text(
            'ITEMS PURCHASED',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.grey.shade400,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),

          // ── Line items ────────────────────────────────────────────
          ...tx.lines.map((line) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${line.productName} × ${line.quantity}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF1A1A2E),
                        ),
                      ),
                    ),
                    _DetailCell(
                      label: '@ ${_peso.format(line.sellingPrice)}',
                      flex: 2,
                      color: Colors.grey.shade600,
                    ),
                    _DetailCell(
                      label: 'cost ${_peso.format(line.costPrice)}',
                      flex: 2,
                      color: Colors.grey.shade500,
                    ),
                    _DetailCell(
                      label: _peso.format(line.revenue),
                      flex: 2,
                      color: const Color(0xFF1A1A2E),
                      bold: true,
                    ),
                    _DetailCell(
                      label: '+${_peso.format(line.revenue - line.cogs)}',
                      flex: 2,
                      color: const Color(0xFF15803D),
                      bold: true,
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              )),

          const SizedBox(height: 8),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 10),

          // ── Footer ────────────────────────────────────────────────
          Row(
            children: [
              Text(
                '$totalItems item${totalItems == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              const Spacer(),
              Text(
                'Total: ',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              Text(
                _peso.format(tx.total),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A1A2E),
                ),
              ),
              const SizedBox(width: 40),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Small detail label cell ────────────────────────────────────────────────────

class _DetailCell extends StatelessWidget {
  const _DetailCell({
    required this.label,
    required this.flex,
    required this.color,
    this.bold = false,
  });

  final String label;
  final int flex;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Text(
        label,
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          color: color,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TRANSACTION CARD (NARROW SCREEN)
// ════════════════════════════════════════════════════════════════════════════════

class _TxCard extends StatelessWidget {
  const _TxCard({
    required this.tx,
    required this.onTap,
  });

  final SaleTransaction tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final NumberFormat peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
    final df = DateFormat('MMM d, yyyy h:mm a');

    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TXN-${tx.id}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  Text(
                    df.format(tx.timestamp),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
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
                        'Total Amount',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      ),
                      Text(
                        peso.format(tx.total),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A1A2E)),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Gross Profit',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      ),
                      Text(
                        peso.format(tx.grossProfit),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF15803D)),
                      ),
                    ],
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
