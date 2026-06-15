import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/app_database.dart';
import '../models/expense.dart';
import '../models/sale_transaction.dart';
import '../providers/app_providers.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _bgColor = Color(0xFFE2E8F0);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
final _dateFmt = DateFormat('MMM d, yyyy · h:mm a');

const _kExpenseCategories = [
  'Cost of Goods',
  'Utilities',
  'Rent',
  'Salaries',
  'Transportation',
  'Supplies',
  'Maintenance',
  'Marketing',
  'Other',
];

// ── Shared field decoration builder ───────────────────────────────────────────

InputDecoration _fieldDecoration({
  String? hint,
  String? prefix,
  Widget? suffix,
}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
    prefixText: prefix,
    prefixStyle: TextStyle(
        color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500),
    suffixIcon: suffix,
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
      borderSide: const BorderSide(color: Colors.redAccent),
    ),
  );
}

// ════════════════════════════════════════════════════════════════════════════════
//  REPORTS SCREEN
// ════════════════════════════════════════════════════════════════════════════════

enum _DateRangeType { today, thisWeek, thisMonth, allTime, custom }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _DateRangeType _selectedRangeType = _DateRangeType.allTime;
  DateTimeRange? _selectedDateRange;

  void _setDateRange(_DateRangeType type) {
    setState(() {
      _selectedRangeType = type;
      final now = DateTime.now();
      switch (type) {
        case _DateRangeType.today:
          _selectedDateRange = DateTimeRange(
            start: DateTime(now.year, now.month, now.day),
            end: DateTime(now.year, now.month, now.day, 23, 59, 59),
          );
          break;
        case _DateRangeType.thisWeek:
          final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
          _selectedDateRange = DateTimeRange(
            start: DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day),
            end: DateTime(now.year, now.month, now.day, 23, 59, 59),
          );
          break;
        case _DateRangeType.thisMonth:
          _selectedDateRange = DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: DateTime(now.year, now.month, now.day, 23, 59, 59),
          );
          break;
        case _DateRangeType.allTime:
          _selectedDateRange = null;
          break;
        case _DateRangeType.custom:
          // Kept as is, handled by the picker
          break;
      }
    });
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _selectedDateRange ??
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
        _selectedDateRange = DateTimeRange(
          start: picked.start,
          end: DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59, 59),
        );
        _selectedRangeType = _DateRangeType.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final txAsync = ref.watch(transactionsProvider);
    final expAsync = ref.watch(expensesProvider);

    // Extract all data
    final allTransactions = txAsync.valueOrNull ?? <SaleTransaction>[];
    final allExpenses = expAsync.valueOrNull ?? <Expense>[];

    // Filter by selected date range
    final transactions = allTransactions.where((tx) {
      if (_selectedDateRange == null) return true;
      return tx.timestamp.isAfter(_selectedDateRange!.start) &&
             tx.timestamp.isBefore(_selectedDateRange!.end);
    }).toList();

    final expenses = allExpenses.where((exp) {
      if (_selectedDateRange == null) return true;
      return exp.timestamp.isAfter(_selectedDateRange!.start) &&
             exp.timestamp.isBefore(_selectedDateRange!.end);
    }).toList();

    // Compute stats locally based on filtered data
    double totalSales = 0.0;
    double cogs = 0.0;
    for (final tx in transactions) {
      totalSales += tx.total;
      cogs += tx.cogs;
    }
    final grossProfit = totalSales - cogs;
    
    double totalExpenses = 0.0;
    for (final exp in expenses) {
      totalExpenses += exp.amount;
    }
    final netProfit = grossProfit - totalExpenses;
    final margin = totalSales > 0 ? (grossProfit / totalSales * 100) : 0.0;

    // Compute top-selling products from filtered transactions
    final Map<String, _ProductStat> productMap = {};
    for (final tx in transactions) {
      for (final line in tx.lines) {
        final key = line.productName;
        final existing = productMap[key];
        productMap[key] = _ProductStat(
          name: key,
          qtySold: (existing?.qtySold ?? 0) + line.quantity,
          revenue: (existing?.revenue ?? 0) + line.revenue,
        );
      }
    }
    final topProducts = productMap.values.toList()
      ..sort((a, b) => b.qtySold.compareTo(a.qtySold));

    return LayoutBuilder(builder: (context, constraints) {
      final isNarrow = constraints.maxWidth < 600;
      // Estimate the height of top elements to calculate remaining height for bottom panels
      final topHeightEstimate = isNarrow ? 550.0 : 420.0;
      final remainingHeight = constraints.maxHeight - topHeightEstimate;
      final bottomPanelHeight = remainingHeight > 450.0 ? remainingHeight : 450.0;

      return Container(
        color: _bgColor,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            // ════════════════════════════════════════════════════════════
            //  FILTER BUTTONS
            // ════════════════════════════════════════════════════════════
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Today',
                    isSelected: _selectedRangeType == _DateRangeType.today,
                    onTap: () => _setDateRange(_DateRangeType.today),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'This Week',
                    isSelected: _selectedRangeType == _DateRangeType.thisWeek,
                    onTap: () => _setDateRange(_DateRangeType.thisWeek),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'This Month',
                    isSelected: _selectedRangeType == _DateRangeType.thisMonth,
                    onTap: () => _setDateRange(_DateRangeType.thisMonth),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'All Time',
                    isSelected: _selectedRangeType == _DateRangeType.allTime,
                    onTap: () => _setDateRange(_DateRangeType.allTime),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    height: 32,
                    width: 1,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton.icon(
                    onPressed: _pickCustomRange,
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(
                      _selectedRangeType == _DateRangeType.custom && _selectedDateRange != null
                          ? '${DateFormat('MM/dd').format(_selectedDateRange!.start)} - ${DateFormat('MM/dd').format(_selectedDateRange!.end)}'
                          : 'Custom Range',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedRangeType == _DateRangeType.custom
                          ? _primaryGreen
                          : Colors.white,
                      foregroundColor: _selectedRangeType == _DateRangeType.custom
                          ? Colors.white
                          : Colors.grey.shade700,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: _selectedRangeType == _DateRangeType.custom
                              ? _primaryGreen
                              : Colors.grey.shade300,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                    ),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton.icon(
                    onPressed: () => _downloadReportPDF(
                      totalSales: totalSales,
                      cogs: cogs,
                      grossProfit: grossProfit,
                      totalExpenses: totalExpenses,
                      netProfit: netProfit,
                      expenses: expenses,
                    ),
                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                    label: const Text('Download PDF', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ════════════════════════════════════════════════════════════
            //  TOP SUMMARY CARDS
            // ════════════════════════════════════════════════════════════
            if (isNarrow)
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: (constraints.maxWidth - 48 - 16) / 2,
                    child: _SummaryCard(
                      isExpanded: false,
                      icon: Icons.bar_chart_rounded,
                      title: 'Total Sales',
                      value: _peso.format(totalSales),
                      subtitle: '${transactions.length} transactions',
                      bgColor: const Color(0xFFEFF6FF),
                      borderColor: const Color(0xFFBFDBFE),
                      iconColor: const Color(0xFF2563EB),
                      valueColor: const Color(0xFF1D4ED8),
                    ),
                  ),
                  SizedBox(
                    width: (constraints.maxWidth - 48 - 16) / 2,
                    child: _SummaryCard(
                      isExpanded: false,
                      icon: Icons.trending_up_rounded,
                      title: 'Gross Profit',
                      value: _peso.format(grossProfit),
                      subtitle: '${margin.toStringAsFixed(1)}% margin',
                      bgColor: const Color(0xFFF0FDF4),
                      borderColor: const Color(0xFFBBF7D0),
                      iconColor: const Color(0xFF16A34A),
                      valueColor: const Color(0xFF15803D),
                    ),
                  ),
                  SizedBox(
                    width: (constraints.maxWidth - 48 - 16) / 2,
                    child: _SummaryCard(
                      isExpanded: false,
                      icon: Icons.trending_down_rounded,
                      title: 'Total Expenses',
                      value: _peso.format(totalExpenses),
                      subtitle: '${expenses.length} recorded',
                      bgColor: const Color(0xFFFFF7ED),
                      borderColor: const Color(0xFFFED7AA),
                      iconColor: const Color(0xFFEA580C),
                      valueColor: const Color(0xFFEA580C),
                    ),
                  ),
                  SizedBox(
                    width: (constraints.maxWidth - 48 - 16) / 2,
                    child: _SummaryCard(
                      isExpanded: false,
                      icon: Icons.show_chart_rounded,
                      title: 'Net Profit',
                      value: _peso.format(netProfit),
                      subtitle: netProfit >= 0 ? '🎉 You are profitable!' : '⚠ Operating at a loss',
                      bgColor: const Color(0xFFFAF5FF),
                      borderColor: const Color(0xFFE9D5FF),
                      iconColor: const Color(0xFF7C3AED),
                      valueColor: netProfit >= 0 ? const Color(0xFF6D28D9) : Colors.red.shade700,
                    ),
                  ),
                ],
              )
            else
              Row(
            children: [
              // Card 1 – Total Sales (blue)
              _SummaryCard(
                icon: Icons.bar_chart_rounded,
                title: 'Total Sales',
                value: _peso.format(totalSales),
                subtitle: '${transactions.length} transactions',
                bgColor: const Color(0xFFEFF6FF),
                borderColor: const Color(0xFFBFDBFE),
                iconColor: const Color(0xFF2563EB),
                valueColor: const Color(0xFF1D4ED8),
              ),
              const SizedBox(width: 16),

              // Card 2 – Gross Profit (green)
              _SummaryCard(
                icon: Icons.trending_up_rounded,
                title: 'Gross Profit',
                value: _peso.format(grossProfit),
                subtitle: '${margin.toStringAsFixed(1)}% margin',
                bgColor: const Color(0xFFF0FDF4),
                borderColor: const Color(0xFFBBF7D0),
                iconColor: const Color(0xFF16A34A),
                valueColor: const Color(0xFF15803D),
              ),
              const SizedBox(width: 16),

              // Card 3 – Total Expenses (orange)
              _SummaryCard(
                icon: Icons.trending_down_rounded,
                title: 'Total Expenses',
                value: _peso.format(totalExpenses),
                subtitle:
                    '${expenses.length} recorded',
                bgColor: const Color(0xFFFFF7ED),
                borderColor: const Color(0xFFFED7AA),
                iconColor: const Color(0xFFEA580C),
                valueColor: const Color(0xFFEA580C),
              ),
              const SizedBox(width: 16),

              // Card 4 – Net Profit (purple)
              _SummaryCard(
                icon: Icons.show_chart_rounded,
                title: 'Net Profit',
                value: _peso.format(netProfit),
                subtitle: netProfit >= 0
                    ? '🎉 You are profitable!'
                    : '⚠ Operating at a loss',
                bgColor: const Color(0xFFFAF5FF),
                borderColor: const Color(0xFFE9D5FF),
                iconColor: const Color(0xFF7C3AED),
                valueColor: netProfit >= 0
                    ? const Color(0xFF6D28D9)
                    : Colors.red.shade700,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // ════════════════════════════════════════════════════════════
          //  PROFIT BREAKDOWN BAR
          // ════════════════════════════════════════════════════════════
          _buildProfitBreakdownCard(
            totalSales: totalSales,
            cogs: cogs,
            expenses: totalExpenses,
            netProfit: netProfit,
          ),
          const SizedBox(height: 24),

          // ════════════════════════════════════════════════════════════
          //  BOTTOM SPLIT PANEL
          // ════════════════════════════════════════════════════════════
          if (isNarrow)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── TOP: Top Selling Products ────────────────────────
                SizedBox(
                  height: 400,
                      child: _WhiteCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.emoji_events_outlined, color: Color(0xFF2563EB), size: 18),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Top Selling Products',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1A1A2E),
                                  ),
                                ),
                                const Spacer(),
                                if (topProducts.isNotEmpty)
                                  Text(
                                    '${topProducts.length} products',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Divider(height: 1, color: Colors.grey.shade200),
                            const SizedBox(height: 8),
                            // Body
                            Expanded(
                              child: topProducts.isEmpty
                                  ? _EmptyState(
                                      icon: Icons.shopping_bag_outlined,
                                      message: 'No sales yet.',
                                      subtitle: 'Complete a sale to see top products.',
                                    )
                                  : _TopProductsList(products: topProducts),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── BOTTOM: Expenses Panel ─────────────────────────────
                    SizedBox(
                      height: 450,
                      child: _WhiteCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF7ED),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.receipt_outlined, color: Color(0xFFEA580C), size: 18),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Expenses',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1A1A2E),
                                  ),
                                ),
                                const Spacer(),
                                if (expenses.isNotEmpty)
                                  Text(
                                    _peso.format(expenses.fold<double>(0, (s, e) => s + e.amount)),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFEA580C),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _AddExpenseForm(),
                            const SizedBox(height: 16),
                            Divider(height: 1, color: Colors.grey.shade200),
                            const SizedBox(height: 8),
                            Expanded(
                              child: expenses.isEmpty
                                  ? _EmptyState(
                                      icon: Icons.receipt_long_outlined,
                                      message: 'No expenses recorded yet.',
                                      subtitle: 'Add an expense above to track costs.',
                                    )
                                  : _ExpenseList(expenses: expenses),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
          else
            SizedBox(
              height: bottomPanelHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                // ── LEFT: Top Selling Products ────────────────────────
                Expanded(
                  child: _WhiteCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.emoji_events_outlined,
                                  color: Color(0xFF2563EB), size: 18),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Top Selling Products',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A1A2E),
                              ),
                            ),
                            const Spacer(),
                            if (topProducts.isNotEmpty)
                              Text(
                                '${topProducts.length} products',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: Colors.grey.shade200),
                        const SizedBox(height: 8),

                        // Body
                        Expanded(
                          child: topProducts.isEmpty
                              ? _EmptyState(
                                  icon: Icons.shopping_bag_outlined,
                                  message: 'No sales yet.',
                                  subtitle:
                                      'Complete a sale to see top products.',
                                )
                              : _TopProductsList(products: topProducts),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // ── RIGHT: Expenses Panel ─────────────────────────────
                Expanded(
                  child: _WhiteCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF7ED),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.receipt_outlined,
                                  color: Color(0xFFEA580C), size: 18),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Expenses',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A1A2E),
                              ),
                            ),
                            const Spacer(),
                            if (expenses.isNotEmpty)
                              Text(
                                _peso.format(expenses.fold<double>(
                                    0, (s, e) => s + e.amount)),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFEA580C),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Add Expense form
                        _AddExpenseForm(),

                        const SizedBox(height: 16),
                        Divider(height: 1, color: Colors.grey.shade200),
                        const SizedBox(height: 8),

                        // Expense list
                        Expanded(
                          child: expenses.isEmpty
                              ? _EmptyState(
                                  icon: Icons.receipt_long_outlined,
                                  message: 'No expenses recorded yet.',
                                  subtitle:
                                      'Add an expense above to track costs.',
                                )
                              : _ExpenseList(expenses: expenses),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
});
}

  Future<void> _downloadReportPDF({
    required double totalSales,
    required double cogs,
    required double grossProfit,
    required double totalExpenses,
    required double netProfit,
    required List<Expense> expenses,
  }) async {
    try {
      final pdf = pw.Document(
        title: 'Financial Report',
        author: "Jimmy's Variety Store POS",
      );

      final String dateSubtitle = _selectedRangeType == _DateRangeType.custom && _selectedDateRange != null
          ? '${DateFormat('MM/dd/yyyy').format(_selectedDateRange!.start)} - ${DateFormat('MM/dd/yyyy').format(_selectedDateRange!.end)}'
          : (_selectedRangeType == _DateRangeType.today ? 'Today' :
             _selectedRangeType == _DateRangeType.thisWeek ? 'This Week' :
             _selectedRangeType == _DateRangeType.thisMonth ? 'This Month' : 'All Time');

      String currency(double val) => 'Php ${val.toStringAsFixed(2)}';

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          header: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Financial Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF007953))),
                pw.SizedBox(height: 4),
                pw.Text(dateSubtitle, style: pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                pw.SizedBox(height: 16),
                pw.Divider(color: const PdfColor.fromInt(0xFF007953), thickness: 2),
                pw.SizedBox(height: 24),
              ],
            );
          },
          build: (context) => [
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Text('Dashboard Summary', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900)),
                  pw.SizedBox(height: 12),
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Total Sales:', style: const pw.TextStyle(fontSize: 12)),
                    pw.Text(currency(totalSales), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF007953))),
                  ]),
                  pw.SizedBox(height: 8),
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Cost of Goods Sold (COGS):', style: const pw.TextStyle(fontSize: 12)),
                    pw.Text(currency(cogs), style: pw.TextStyle(fontSize: 12, color: PdfColors.red700)),
                  ]),
                  pw.SizedBox(height: 8),
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Gross Profit:', style: const pw.TextStyle(fontSize: 12)),
                    pw.Text(currency(grossProfit), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF007953))),
                  ]),
                  pw.SizedBox(height: 8),
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Total Expenses:', style: const pw.TextStyle(fontSize: 12)),
                    pw.Text(currency(totalExpenses), style: pw.TextStyle(fontSize: 12, color: const PdfColor.fromInt(0xFFEA580C))),
                  ]),
                  pw.SizedBox(height: 12),
                  pw.Divider(color: PdfColors.grey300),
                  pw.SizedBox(height: 12),
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('Net Profit:', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                    pw.Text(currency(netProfit), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: netProfit >= 0 ? const PdfColor.fromInt(0xFF6D28D9) : PdfColors.red700)),
                  ]),
                ]
              )
            ),
            pw.SizedBox(height: 32),
            pw.Text('Categorized Expenses', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900)),
            pw.SizedBox(height: 12),
            if (expenses.isEmpty)
              pw.Text('No expenses recorded for this period.', style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey600))
            else
              pw.TableHelper.fromTextArray(
                context: context,
                headers: ['Date', 'Description', 'Amount'],
                data: expenses.map((e) => [
                  DateFormat('MM/dd/yyyy').format(e.timestamp),
                  e.description,
                  currency(e.amount)
                ]).toList(),
                headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEA580C)),
                cellStyle: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
                cellAlignment: pw.Alignment.centerLeft,
                columnWidths: {
                  0: const pw.FlexColumnWidth(1),
                  1: const pw.FlexColumnWidth(3),
                  2: const pw.FlexColumnWidth(1),
                },
              ),
          ]
        )
      );

      final bytes = await pdf.save();
      await Printing.sharePdf(bytes: bytes, filename: 'Financial_Report_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e'), backgroundColor: Colors.red.shade600));
      }
    }
  }

}

// ════════════════════════════════════════════════════════════════════════════════
//  PROFIT BREAKDOWN CARD
// ════════════════════════════════════════════════════════════════════════════════

Widget _buildProfitBreakdownCard({
  required double totalSales,
  required double cogs,
  required double expenses,
  required double netProfit,
}) {

  // Compute percentages relative to total sales
  final cogsPercent = totalSales > 0 ? (cogs / totalSales * 100) : 0.0;
  final expPercent = totalSales > 0 ? (expenses / totalSales * 100) : 0.0;
  final netPercent = totalSales > 0 ? (netProfit.abs() / totalSales * 100) : 0.0;

  // Flex values (minimum 1 so zero segments still render a sliver)
  final cogsFlex = (cogsPercent * 100).round().clamp(1, 10000);
  final expFlex = (expPercent * 100).round().clamp(1, 10000);
  final netFlex = (netPercent * 100).round().clamp(1, 10000);

  // Fallback when no data
  final hasData = totalSales > 0;

  final isLoss = netProfit < 0;

  return Container(
    padding: const EdgeInsets.all(16),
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Title ──────────────────────────────────────────────────────
        const Text(
          'Profit Breakdown',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1A1A2E),
          ),
        ),
        const SizedBox(height: 16),

        // ── Stacked bar ───────────────────────────────────────────────
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            height: 32,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(24),
            ),
            child: hasData
                ? Row(
                    children: [
                      Expanded(
                        flex: cogsFlex,
                        child: Container(
                          color: Colors.orange.shade700,
                          alignment: Alignment.center,
                          child: Text(
                            'COGS ${cogsPercent.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: expFlex,
                        child: Container(
                          color: Colors.amber.shade500,
                          alignment: Alignment.center,
                          child: Text(
                            'Exp ${expPercent.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: netFlex,
                        child: Container(
                          color: isLoss
                              ? Colors.red.shade400
                              : const Color(0xFF16A34A),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            isLoss
                                ? 'Loss ${netPercent.toStringAsFixed(0)}%'
                                : 'Profit ${netPercent.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(
                    child: Text(
                      'No sales data yet',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),

        // ── Legend ─────────────────────────────────────────────────────
        Row(
          children: [
            _LegendDot(color: Colors.orange.shade700, label: 'Cost of Goods'),
            const SizedBox(width: 16),
            _LegendDot(color: Colors.amber.shade500, label: 'Expenses'),
            const SizedBox(width: 16),
            _LegendDot(
                color: const Color(0xFF16A34A), label: 'Net Profit'),
          ],
        ),
      ],
    ),
  );
}

// ── Legend dot helper ──────────────────────────────────────────────────────────

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }
}

// ── Filter chip helper ─────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _primaryGreen : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? _primaryGreen : Colors.grey.shade300,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : Colors.grey.shade700,
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  SUMMARY CARD
// ════════════════════════════════════════════════════════════════════════════════

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.bgColor,
    required this.borderColor,
    required this.iconColor,
    required this.valueColor,
    this.isExpanded = true,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color bgColor;
  final Color borderColor;
  final Color iconColor;
  final Color valueColor;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final card = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Title row with icon
            Row(
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Big value
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),

            // Subtitle
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );

    if (isExpanded) {
      return Expanded(child: card);
    }
    return card;
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  WHITE CARD CONTAINER
// ════════════════════════════════════════════════════════════════════════════════

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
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
      child: child,
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  EMPTY STATE PLACEHOLDER
// ════════════════════════════════════════════════════════════════════════════════

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.message,
    required this.subtitle,
  });

  final IconData icon;
  final String message;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: Colors.grey.shade300),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  TOP PRODUCTS LIST
// ════════════════════════════════════════════════════════════════════════════════

class _ProductStat {
  _ProductStat({
    required this.name,
    required this.qtySold,
    required this.revenue,
  });

  final String name;
  final int qtySold;
  final double revenue;
}

class _TopProductsList extends StatelessWidget {
  const _TopProductsList({required this.products});
  final List<_ProductStat> products;

  @override
  Widget build(BuildContext context) {
    final maxQty = products.first.qtySold;

    return ListView.separated(
      padding: const EdgeInsets.only(right: 16),
      itemCount: products.length > 10 ? 10 : products.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, color: Colors.grey.shade100),
      itemBuilder: (_, i) {
        final p = products[i];
        final frac = maxQty > 0 ? p.qtySold / maxQty : 0.0;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              // Rank badge
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == 0
                      ? const Color(0xFFFEF9C3)
                      : i == 1
                          ? const Color(0xFFF1F5F9)
                          : i == 2
                              ? const Color(0xFFFFF7ED)
                              : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: i == 0
                        ? const Color(0xFFCA8A04)
                        : i == 1
                            ? Colors.blueGrey
                            : i == 2
                                ? const Color(0xFFEA580C)
                                : Colors.grey.shade500,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Name + progress bar
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A2E),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 4,
                        backgroundColor: Colors.grey.shade200,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            _primaryGreen),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // Stats
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${p.qtySold} sold',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  Text(
                    _peso.format(p.revenue),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  ADD EXPENSE FORM
// ════════════════════════════════════════════════════════════════════════════════

class _AddExpenseForm extends ConsumerStatefulWidget {
  @override
  ConsumerState<_AddExpenseForm> createState() => _AddExpenseFormState();
}

class _AddExpenseFormState extends ConsumerState<_AddExpenseForm> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  String? _selectedCategory;
  String? _selectedMonth;
  bool _saving = false;

  static const _kMonths = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  @override
  void initState() {
    super.initState();
    _selectedMonth = _kMonths[DateTime.now().month - 1];
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final desc = _descCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim());

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount')),
      );
      return;
    }

    setState(() => _saving = true);

    final fullDesc = [
      ?_selectedCategory,
      if (desc.isNotEmpty) desc,
    ].join(' – ');

    final monthIndex = _selectedMonth != null ? _kMonths.indexOf(_selectedMonth!) + 1 : DateTime.now().month;
    final timestamp = DateTime(DateTime.now().year, monthIndex, 1, 12, 0);

    try {
      await ref
          .read(expensesProvider.notifier)
          .add(fullDesc.isEmpty ? 'Other' : fullDesc, amount, timestamp: timestamp);
      if (mounted) {
        _descCtrl.clear();
        _amountCtrl.clear();
        setState(() {
          _selectedCategory = null;
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add expense: $e')),
        );
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Row 1: Month dropdown + Category dropdown + Description ────────────────────
        Row(
          children: [
            Expanded(
              flex: 1,
              child: InputDecorator(
                decoration: _fieldDecoration(hint: null),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedMonth,
                    isDense: true,
                    isExpanded: true,
                    hint: Text('Month',
                        style: TextStyle(
                            color: Colors.grey.shade400, fontSize: 13)),
                    icon: Icon(Icons.keyboard_arrow_down_rounded,
                        color: Colors.grey.shade500, size: 18),
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF1A1A2E)),
                    items: _kMonths
                        .map((m) => DropdownMenuItem(
                            value: m,
                            child: Text(m,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedMonth = v),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 1,
              child: InputDecorator(
                decoration: _fieldDecoration(hint: null),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedCategory,
                    isDense: true,
                    isExpanded: true,
                    hint: Text('Category',
                        style: TextStyle(
                            color: Colors.grey.shade400, fontSize: 13)),
                    icon: Icon(Icons.keyboard_arrow_down_rounded,
                        color: Colors.grey.shade500, size: 18),
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF1A1A2E)),
                    items: _kExpenseCategories
                        .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(c,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCategory = v),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _descCtrl,
                style: const TextStyle(fontSize: 13),
                decoration: _fieldDecoration(hint: 'Description (optional)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── Row 2: Amount + Add button ────────────────────────────────
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                ],
                style: const TextStyle(fontSize: 13),
                onSubmitted: (_) => _saving ? null : _add(),
                decoration: _fieldDecoration(hint: '0.00', prefix: '₱ '),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 42,
              child: ElevatedButton(
                onPressed: _saving ? null : _add,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryGreen,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade300,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text(
                        '+ Add',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  EXPENSE LIST
// ════════════════════════════════════════════════════════════════════════════════

class _ExpenseList extends ConsumerWidget {
  const _ExpenseList({required this.expenses});
  final List<Expense> expenses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Show newest first
    final sorted = [...expenses]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return ListView.separated(
      padding: const EdgeInsets.only(right: 16),
      itemCount: sorted.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, color: Colors.grey.shade100),
      itemBuilder: (_, i) {
        final e = sorted[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              // Orange dot
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFEA580C),
                ),
              ),
              const SizedBox(width: 10),

              // Description + date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      e.description,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1A1A2E),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _dateFmt.format(e.timestamp),
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),

              // Amount
              Text(
                _peso.format(e.amount),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFEA580C),
                ),
              ),
              const SizedBox(width: 8),

              // Delete
              GestureDetector(
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      title: const Text('Delete expense?'),
                      content: Text(
                          'Remove "${e.description}" (${_peso.format(e.amount)})?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ref
                        .read(expensesProvider.notifier)
                        .delete(e.id!);
                  }
                },
                child: Icon(Icons.close,
                    size: 16, color: Colors.grey.shade400),
              ),
            ],
          ),
        );
      },
    );
  }
}
