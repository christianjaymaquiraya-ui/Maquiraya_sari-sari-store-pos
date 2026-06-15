import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';
import '../models/sale_transaction.dart';
import '../providers/app_providers.dart';
import '../widgets/custom_date_picker.dart';
import '../data/app_database.dart';

// ─── Formatters ───────────────────────────────────────────────────────────────

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
final _dateTimeFmt = DateFormat('MMM d, y · h:mm a');

// ─── Date-filter enum ─────────────────────────────────────────────────────────

enum _DateRange { day, week, month, year, allTime, custom }

// ─── Filter state ─────────────────────────────────────────────────────────────

class _DashboardFilter {
  final _DateRange dateRange;
  final DateTimeRange? customRange;
  final String itemSearch;

  const _DashboardFilter({
    this.dateRange = _DateRange.allTime,
    this.customRange,
    this.itemSearch = '',
  });

  _DashboardFilter copyWith({
    _DateRange? dateRange,
    Object? customRange = _sentinel,
    String? itemSearch,
  }) =>
      _DashboardFilter(
        dateRange: dateRange ?? this.dateRange,
        customRange: customRange == _sentinel
            ? this.customRange
            : customRange as DateTimeRange?,
        itemSearch: itemSearch ?? this.itemSearch,
      );
}

const _sentinel = Object();

final _filterProvider =
    StateProvider<_DashboardFilter>((_) => const _DashboardFilter());

// ─── Filter helpers ───────────────────────────────────────────────────────────

List<SaleTransaction> _applyTxFilter(
    List<SaleTransaction> all, _DashboardFilter f) {
  final range = _dateRange(f);
  return all.where((tx) {
    if (range != null) {
      if (tx.timestamp.isBefore(range.start)) return false;
      if (!tx.timestamp.isBefore(range.end)) return false;
    }
    if (f.itemSearch.isNotEmpty) {
      final q = f.itemSearch.toLowerCase();
      if (!tx.lines.any((l) => l.productName.toLowerCase().contains(q))) {
        return false;
      }
    }
    return true;
  }).toList();
}

List<Expense> _applyExpFilter(List<Expense> all, _DashboardFilter f) {
  final range = _dateRange(f);
  if (range == null) return all;
  return all.where((e) {
    if (e.timestamp.isBefore(range.start)) return false;
    if (!e.timestamp.isBefore(range.end)) return false;
    return true;
  }).toList();
}

DateTimeRange? _dateRange(_DashboardFilter f) {
  final now = DateTime.now();
  switch (f.dateRange) {
    case _DateRange.day:
      final s = DateTime(now.year, now.month, now.day);
      return DateTimeRange(start: s, end: s.add(const Duration(days: 1)));
    case _DateRange.week:
      final s = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: now.weekday - 1));
      return DateTimeRange(start: s, end: s.add(const Duration(days: 7)));
    case _DateRange.month:
      final s = DateTime(now.year, now.month, 1);
      return DateTimeRange(
          start: s, end: DateTime(now.year, now.month + 1, 1));
    case _DateRange.year:
      final s = DateTime(now.year, 1, 1);
      return DateTimeRange(start: s, end: DateTime(now.year + 1, 1, 1));
    case _DateRange.allTime:
      return null;
    case _DateRange.custom:
      if (f.customRange != null) {
        return DateTimeRange(
          start: f.customRange!.start,
          end: f.customRange!.end.add(const Duration(days: 1)),
        );
      }
      return null;
  }
}

// ─── DashboardScreen ──────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applyCustomRange(DateTimeRange range) {
    final filter = ref.read(_filterProvider);
    ref.read(_filterProvider.notifier).state = filter.copyWith(
      dateRange: _DateRange.custom,
      customRange: range,
    );
  }

  void _showReceipt(SaleTransaction tx) {
    showDialog(
      context: context,
      builder: (_) => ReceiptDialog(
        transaction: tx,
        onVoidSuccess: () {
          ref.invalidate(transactionsProvider);
          ref.read(productListProvider.notifier).refresh();
          if (mounted) setState(() {});
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(_filterProvider);
    final txAsync = ref.watch(transactionsProvider);
    final expAsync = ref.watch(expensesProvider);

    final filteredTx = _applyTxFilter(txAsync.valueOrNull ?? [], filter);
    final filteredExp = _applyExpFilter(expAsync.valueOrNull ?? [], filter);

    final totalSales = filteredTx.fold<double>(0, (s, t) => s + t.total);
    final cogs = filteredTx.fold<double>(0, (s, t) => s + t.cogs);
    final grossProfit = totalSales - cogs;
    final totalExpenses = filteredExp.fold<double>(0, (s, e) => s + e.amount);
    final netProfit = grossProfit - totalExpenses;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(transactionsProvider);
              ref.read(expensesProvider.notifier).refresh();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Filter bar ─────────────────────────────────────────────────
          _FilterBar(
            filter: filter,
            searchCtrl: _searchCtrl,
            onCustomRange: _applyCustomRange,
            onClearDates: () {
              ref.read(_filterProvider.notifier).state =
                  filter.copyWith(dateRange: _DateRange.allTime, customRange: null);
            },
            onSearchChanged: (v) {
              ref.read(_filterProvider.notifier).state =
                  filter.copyWith(itemSearch: v);
            },
          ),

          // ── Scrollable body ────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Summary cards
                  LayoutBuilder(builder: (context, c) {
                    final cross = (c.maxWidth / 260).floor().clamp(1, 4);
                    return GridView.count(
                      crossAxisCount: cross,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.7,
                      children: [
                        _StatCard(
                          label: 'Total Sales',
                          value: _peso.format(totalSales),
                          icon: Icons.trending_up,
                          color: Colors.blue,
                        ),
                        _StatCard(
                          label: 'Gross Profit',
                          value: _peso.format(grossProfit),
                          icon: Icons.savings_outlined,
                          color: Colors.green,
                          subtitle: 'Sales − COGS (${_peso.format(cogs)})',
                        ),
                        _StatCard(
                          label: 'Total Expenses',
                          value: _peso.format(totalExpenses),
                          icon: Icons.receipt_long_outlined,
                          color: Colors.orange,
                        ),
                        _StatCard(
                          label: 'Net Profit',
                          value: _peso.format(netProfit),
                          icon: Icons.account_balance_wallet_outlined,
                          color: netProfit >= 0 ? Colors.teal : Colors.red,
                          subtitle: 'Gross Profit − Expenses',
                        ),
                      ],
                    );
                  }),

                  const SizedBox(height: 24),

                  // Transactions header
                  Row(
                    children: [
                      Text('Transactions',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text('${filteredTx.length}'),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Transactions list
                  Card(
                    child: txAsync.isLoading
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : txAsync.hasError
                            ? Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text('Failed: ${txAsync.error}'),
                              )
                            : filteredTx.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(
                                      child: Text(
                                        'No transactions found.',
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: filteredTx.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1),
                                    itemBuilder: (_, i) {
                                      final t = filteredTx[i];
                                      final itemQty = t.lines.fold<int>(
                                          0, (a, l) => a + l.quantity);
                                      return ListTile(
                                        onTap: () => _showReceipt(t),
                                        leading: const CircleAvatar(
                                          child: Icon(
                                              Icons.point_of_sale_outlined,
                                              size: 18),
                                        ),
                                        title: Text(
                                            _dateTimeFmt.format(t.timestamp)),
                                        subtitle: Text(
                                          '$itemQty item${itemQty == 1 ? '' : 's'} · '
                                          'profit ${_peso.format(t.grossProfit)}',
                                        ),
                                        trailing: Text(
                                          _peso.format(t.total),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                      );
                                    },
                                  ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Filter Bar ───────────────────────────────────────────────────────────────

final _mdyFmt = DateFormat('MM/dd/yyyy');

class _FilterBar extends StatefulWidget {
  const _FilterBar({
    required this.filter,
    required this.searchCtrl,
    required this.onCustomRange,
    required this.onClearDates,
    required this.onSearchChanged,
  });

  final _DashboardFilter filter;
  final TextEditingController searchCtrl;
  final void Function(DateTimeRange) onCustomRange;
  final VoidCallback onClearDates;
  final ValueChanged<String> onSearchChanged;

  @override
  State<_FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends State<_FilterBar> {
  DateTime? _startDate;
  DateTime? _endDate;

  String _fmtDate(DateTime? d) =>
      d == null ? 'mm/dd/yyyy' : _mdyFmt.format(d);

  Future<void> _pickStart() async {
    final picked = await showCustomDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked;
      if (_endDate != null && _endDate!.isBefore(picked)) _endDate = null;
    });
    _apply();
  }

  Future<void> _pickEnd() async {
    final picked = await showCustomDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate ?? DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = picked);
    _apply();
  }

  void _apply() {
    if (_startDate == null && _endDate == null) {
      widget.onClearDates();
      return;
    }
    final start = _startDate ?? _endDate!;
    final end = _endDate ?? _startDate!;
    widget.onCustomRange(DateTimeRange(start: start, end: end));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      color: scheme.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // ── Date range pickers ─────────────────────────────────────────
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: _DatePickerField(
                    label: 'Start Date',
                    value: _fmtDate(_startDate),
                    hasValue: _startDate != null,
                    onTap: _pickStart,
                    onClear: () {
                      setState(() => _startDate = null);
                      _apply();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: _DatePickerField(
                    label: 'End Date',
                    value: _fmtDate(_endDate),
                    hasValue: _endDate != null,
                    onTap: _pickEnd,
                    onClear: () {
                      setState(() => _endDate = null);
                      _apply();
                    },
                  ),
                ),
              ],
            ),
          ),

          // ── Item search ────────────────────────────────────────────────
          SizedBox(
            width: 220,
            height: 44,
            child: TextField(
              controller: widget.searchCtrl,
              onChanged: widget.onSearchChanged,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search by item name…',
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: widget.searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () {
                          widget.searchCtrl.clear();
                          widget.onSearchChanged('');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Single date picker field ─────────────────────────────────────────────────

class _DatePickerField extends StatelessWidget {
  const _DatePickerField({
    required this.label,
    required this.value,
    required this.hasValue,
    required this.onTap,
    required this.onClear,
  });

  final String label;
  final String value;
  final bool hasValue;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isHint = !hasValue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasValue ? scheme.primary : Colors.grey.shade300,
                width: hasValue ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      color: isHint ? Colors.grey.shade400 : scheme.onSurface,
                      fontWeight: isHint ? FontWeight.w400 : FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasValue) ...[
                  GestureDetector(
                    onTap: onClear,
                    child: Icon(Icons.close,
                        size: 16, color: Colors.grey.shade500),
                  ),
                  const SizedBox(width: 4),
                ],
                const Icon(Icons.calendar_month, size: 18, color: Colors.black87),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Summary card ─────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.grey)),
                ),
              ],
            ),
            const Spacer(),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Receipt Dialog ───────────────────────────────────────────────────────────

class ReceiptDialog extends StatelessWidget {
  const ReceiptDialog({
    super.key,
    required this.transaction,
    this.onVoidSuccess,
  });

  final SaleTransaction transaction;
  final VoidCallback? onVoidSuccess;

  @override
  Widget build(BuildContext context) {
    final lines = transaction.lines;
    final grandTotal = transaction.total;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Dialog header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 8, 0),
              child: Row(
                children: [
                  Text(
                    _dateTimeFmt.format(transaction.timestamp),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(color: Colors.grey),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Table header row
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Text('Name',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: Colors.grey)),
                          ),
                          SizedBox(
                            width: 72,
                            child: Text('Price',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: Colors.grey)),
                          ),
                          SizedBox(
                            width: 36,
                            child: Text('Qty',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: Colors.grey)),
                          ),
                          SizedBox(
                            width: 76,
                            child: Text('Total',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: Colors.grey)),
                          ),
                        ],
                      ),
                    ),

                    // Item rows
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: lines.length,
                      itemBuilder: (_, i) {
                        final l = lines[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 7),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(l.productName,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500)),
                              ),
                              SizedBox(
                                width: 72,
                                child: Text(
                                    _peso.format(l.sellingPrice),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                              SizedBox(
                                width: 36,
                                child: Text('×${l.quantity}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey)),
                              ),
                              SizedBox(
                                width: 76,
                                child: Text(_peso.format(l.revenue),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                    const Divider(height: 24),

                    // Totals
                    _TotalRow(
                        label: 'Subtotal', value: grandTotal),
                    const SizedBox(height: 4),
                    _TotalRow(
                        label: 'Grand Total',
                        value: grandTotal,
                        bold: true,
                        large: true),

                    const SizedBox(height: 20),

                    // Footer
                    const Center(
                      child: Text(
                        'Thank You! Visit again!',
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Void Transaction Button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Void Transaction'),
                              content: const Text('Are you sure you want to void this transaction? This action cannot be undone.'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                                  child: const Text('Void'),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            await AppDatabase.instance.voidTransaction('TXN-${transaction.id}');
                            if (onVoidSuccess != null) {
                              onVoidSuccess!();
                            }
                            if (context.mounted) {
                              Navigator.pop(context); // Close receipt dialog
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Void Transaction',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.large = false,
  });

  final String label;
  final double value;
  final bool bold;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      fontSize: large ? 16 : 14,
    );
    return Row(
      children: [
        const Spacer(),
        Text(label,
            style: style.copyWith(color: Colors.grey.shade700)),
        const SizedBox(width: 24),
        SizedBox(
          width: 104,
          child: Text(
            _peso.format(value),
            textAlign: TextAlign.right,
            style: style,
          ),
        ),
      ],
    );
  }
}

