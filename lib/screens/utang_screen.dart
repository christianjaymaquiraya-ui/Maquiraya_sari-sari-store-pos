import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../providers/app_providers.dart';
import '../services/pdf_service.dart';

// ── Constants ──────────────────────────────────────────────────────────────────

const _primaryGreen = Color(0xFF007953);
const _bgColor = Color(0xFFE2E8F0);
const _dangerRed = Color(0xFFDC2626);
const _warningAmber = Color(0xFFF59E0B);

final _peso = NumberFormat.currency(locale: 'en_PH', symbol: '₱');
final _dateFmt = DateFormat('MMM d, yyyy');
final _timeFmt = DateFormat('h:mm a');

// ════════════════════════════════════════════════════════════════════════════════
//  UTANG (ACCOUNTS RECEIVABLE) SCREEN
// ════════════════════════════════════════════════════════════════════════════════

class UtangScreen extends ConsumerStatefulWidget {
  const UtangScreen({super.key});

  @override
  ConsumerState<UtangScreen> createState() => _UtangScreenState();
}

class _UtangScreenState extends ConsumerState<UtangScreen> {
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  bool _isSettling = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Settle / Mark as Paid ─────────────────────────────────────────────
  Future<void> _settleDebt(Map<String, dynamic> utang) async {
    final id = utang['id'] as int;
    final name = utang['customer_name'] as String? ?? 'Unknown';
    final amount = (utang['total_amount'] as num?)?.toDouble() ?? 0;

    // Confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _primaryGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.check_circle_outline,
                  color: _primaryGreen, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Settle Debt',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirm that $name has paid their debt?',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Amount to settle',
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey.shade600)),
                  Text(
                    _peso.format(amount),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 16, color: Colors.amber.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This will record the sale in your daily transactions.',
                      style: TextStyle(
                          fontSize: 12, color: Colors.amber.shade800),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: TextStyle(color: Colors.grey.shade600)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Confirm Payment'),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryGreen,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSettling = true);

    try {
      final db = ref.read(databaseProvider);
      await db.markUtangAsPaid(id);

      // Refresh all relevant providers.
      ref.invalidate(unpaidUtangProvider);
      ref.invalidate(transactionsProvider);
      ref.invalidate(dashboardProvider);
      await ref.read(productListProvider.notifier).refresh();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$name\'s debt of ${_peso.format(amount)} has been settled!',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: _primaryGreen,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to settle debt: $e'),
          backgroundColor: _dangerRed,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSettling = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final utangAsync = ref.watch(unpaidUtangProvider);

    return LayoutBuilder(builder: (context, constraints) {
      final isNarrow = constraints.maxWidth < 600;
      return Container(
        color: _bgColor,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // ══════════════════════════════════════════════════════
          //  HEADER
          // ══════════════════════════════════════════════════════
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _dangerRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.account_balance_wallet_outlined,
                    color: _dangerRed, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accounts Receivable (Utang)',
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1A1A2E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Track and settle unpaid customer debts',
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ══════════════════════════════════════════════════════
          //  SEARCH BAR
          // ══════════════════════════════════════════════════════
          SizedBox(
            height: 44,
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v),
              style:
                  const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
              decoration: InputDecoration(
                hintText: 'Search by customer name...',
                hintStyle:
                    TextStyle(color: Colors.grey.shade400, fontSize: 13),
                prefixIcon: Icon(Icons.search,
                    color: Colors.grey.shade400, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close,
                            size: 16, color: Colors.grey.shade500),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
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
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: _primaryGreen, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ══════════════════════════════════════════════════════
          //  CONTENT
          // ══════════════════════════════════════════════════════
          Expanded(
            child: utangAsync.when(
              loading: () => const Center(
                  child: CircularProgressIndicator(color: _primaryGreen)),
              error: (e, _) =>
                  Center(child: Text('Error loading utang: $e')),
              data: (list) {
                // Apply search filter.
                final filtered = _searchQuery.isEmpty
                    ? list
                    : list.where((u) {
                        final name = (u['customer_name'] as String? ?? '')
                            .toLowerCase();
                        return name.contains(_searchQuery.toLowerCase());
                      }).toList();

                if (list.isEmpty) {
                  return _buildEmptyState();
                }

                if (filtered.isEmpty) {
                  return _buildNoResultsState();
                }

                // Summary stats
                final totalDebt = filtered.fold<double>(
                    0,
                    (s, u) =>
                        s +
                        ((u['total_amount'] as num?)?.toDouble() ?? 0));

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Summary cards ────────────────────────────
                    if (isNarrow)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _StatCard(
                            isExpanded: false,
                            icon: Icons.people_outline,
                            label: 'Unpaid Accounts',
                            value: '${filtered.length}',
                            bgColor: const Color(0xFFFEF2F2),
                            borderColor: const Color(0xFFFECACA),
                            valueColor: _dangerRed,
                            iconColor: _dangerRed,
                          ),
                          const SizedBox(height: 12),
                          _StatCard(
                            isExpanded: false,
                            icon: Icons.account_balance_outlined,
                            label: 'Total Outstanding',
                            value: _peso.format(totalDebt),
                            bgColor: const Color(0xFFFFFBEB),
                            borderColor: const Color(0xFFFDE68A),
                            valueColor: const Color(0xFFB45309),
                            iconColor: _warningAmber,
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          _StatCard(
                            icon: Icons.people_outline,
                            label: 'Unpaid Accounts',
                            value: '${filtered.length}',
                            bgColor: const Color(0xFFFEF2F2),
                            borderColor: const Color(0xFFFECACA),
                            valueColor: _dangerRed,
                            iconColor: _dangerRed,
                          ),
                          const SizedBox(width: 16),
                          _StatCard(
                            icon: Icons.account_balance_outlined,
                            label: 'Total Outstanding',
                            value: _peso.format(totalDebt),
                            bgColor: const Color(0xFFFFFBEB),
                            borderColor: const Color(0xFFFDE68A),
                            valueColor: const Color(0xFFB45309),
                            iconColor: _warningAmber,
                          ),
                        ],
                      ),
                    const SizedBox(height: 20),

                    // ── Utang cards list ─────────────────────────
                    Expanded(
                      child: ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 12),
                        padding: const EdgeInsets.only(bottom: 16),
                        itemBuilder: (_, i) {
                          final utang = filtered[i];
                          return _UtangCard(
                            utang: utang,
                            onSettle: () => _settleDebt(utang),
                            isSettling: _isSettling,
                            isNarrow: isNarrow,
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
    });
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFBBF7D0), width: 2),
            ),
            child: const Icon(Icons.check_circle_outline,
                size: 48, color: Color(0xFF15803D)),
          ),
          const SizedBox(height: 20),
          Text(
            'No Outstanding Debts!',
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A2E),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'All customer accounts are settled. Great job!',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            'No results for "$_searchQuery"',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Try a different customer name.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
//  STAT CARD
// ════════════════════════════════════════════════════════════════════════════════

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.bgColor,
    required this.borderColor,
    required this.valueColor,
    required this.iconColor,
    this.isExpanded = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color bgColor;
  final Color borderColor;
  final Color valueColor;
  final Color iconColor;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final card = Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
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
//  UTANG CARD
// ════════════════════════════════════════════════════════════════════════════════

class _UtangCard extends StatelessWidget {
  const _UtangCard({
    required this.utang,
    required this.onSettle,
    required this.isSettling,
    this.isNarrow = false,
  });

  final Map<String, dynamic> utang;
  final VoidCallback onSettle;
  final bool isSettling;
  final bool isNarrow;

  @override
  Widget build(BuildContext context) {
    final name = utang['customer_name'] as String? ?? 'Unknown';
    final amount = (utang['total_amount'] as num?)?.toDouble() ?? 0;
    final summary = utang['items_summary'] as String? ?? '';
    final timestampStr = utang['timestamp'] as String?;
    final date = timestampStr != null ? DateTime.tryParse(timestampStr) : null;

    // Calculate days outstanding.
    final daysAgo = date != null ? DateTime.now().difference(date).inDays : 0;
    final isOverdue = daysAgo > 7;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOverdue
              ? const Color(0xFFFECACA)
              : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: isNarrow ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAvatar(name, isOverdue),
                const SizedBox(width: 16),
                Expanded(child: _buildDetails(name, isOverdue, daysAgo, date, summary)),
              ],
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: Colors.grey.shade200),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Outstanding',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _peso.format(amount),
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _dangerRed,
                      ),
                    ),
                  ],
                ),
                _buildActionButtons(context),
              ],
            ),
          ],
        ) : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Avatar / Initial ────────────────────────────────
            _buildAvatar(name, isOverdue),
            const SizedBox(width: 16),

            // ── Details ─────────────────────────────────────────
            Expanded(child: _buildDetails(name, isOverdue, daysAgo, date, summary)),
            const SizedBox(width: 20),

            // ── Amount + Settle button ──────────────────────────
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _peso.format(amount),
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _dangerRed,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Outstanding',
                  style: TextStyle(
                      fontSize: 11, color: Colors.grey.shade400),
                ),
                const SizedBox(height: 14),
                _buildActionButtons(context),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(String name, bool isOverdue) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isOverdue
              ? [const Color(0xFFFEE2E2), const Color(0xFFFECACA)]
              : [const Color(0xFFEFF6FF), const Color(0xFFBFDBFE)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: isOverdue
              ? _dangerRed
              : const Color(0xFF1D4ED8),
        ),
      ),
    );
  }

  Widget _buildDetails(String name, bool isOverdue, int daysAgo, DateTime? date, String summary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Customer name + overdue badge
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1A1A2E),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isOverdue) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: const Color(0xFFFECACA)),
                ),
                child: Text(
                  '$daysAgo days',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _dangerRed,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),

        // Date
        Row(
          children: [
            Icon(Icons.calendar_today_outlined,
                size: 13, color: Colors.grey.shade400),
            const SizedBox(width: 6),
            Text(
              date != null
                  ? '${_dateFmt.format(date)} at ${_timeFmt.format(date)}'
                  : 'No date',
              style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade500),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Items summary
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.shopping_bag_outlined,
                  size: 14, color: Colors.grey.shade400),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  summary.isNotEmpty ? summary : 'No items recorded',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 38,
          width: 38,
          child: IconButton(
            onPressed: () => PdfService.downloadUtangStatement(context, utang),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            color: _primaryGreen,
            tooltip: 'Download Statement',
            style: IconButton.styleFrom(
              backgroundColor: _primaryGreen.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 38,
          child: FilledButton.icon(
            onPressed: isSettling ? null : onSettle,
            icon: isSettling
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_circle_outline, size: 16),
            label: Text(
              isSettling ? 'Settling...' : 'Settle Debt',
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _primaryGreen,
              disabledBackgroundColor: _primaryGreen.withValues(alpha: 0.5),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
      ],
    );
  }
}
