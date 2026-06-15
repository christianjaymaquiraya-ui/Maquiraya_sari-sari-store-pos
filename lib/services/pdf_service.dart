import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/cart_item.dart';
import '../models/sale_transaction.dart';
import '../models/product.dart';

// ════════════════════════════════════════════════════════════════════════════════
//  PDF SERVICE — generates receipt and ledger report PDFs
//  Uses Printing.sharePdf which works on Web, Windows, Android, iOS
// ════════════════════════════════════════════════════════════════════════════════

class PdfService {
  static final _dateFmt = DateFormat('M/d/yyyy, h:mm:ss a');
  static final _dateFmtShort = DateFormat('MM/dd/yyyy');
  static final _timeFmtShort = DateFormat('h:mm a');

  /// Format currency with "Php " prefix instead of ₱ to avoid font issues
  static String _formatCurrency(double amount) {
    return 'Php ${amount.toStringAsFixed(2)}';
  }

  // ── File saving helper ────────────────────────────────────────────────────
  static Future<void> _saveAndOpenPdf(List<int> bytes, String filename) async {
    Directory? dir;
    try {
      if (Platform.isIOS) {
        dir = await getApplicationDocumentsDirectory();
      } else {
        dir = await getDownloadsDirectory();
        dir ??= await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      dir = await getApplicationDocumentsDirectory();
    }
    
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes);
    await OpenFilex.open(file.path);
  }

  // ── Single receipt (from ReceiptDialog) ───────────────────────────────────

  static Future<void> downloadSingleReceipt(
    BuildContext context, {
    required List<CartItem> cartItems,
    required double total,
    required double cash,
    required double change,
    required String transactionId,
    double discount = 0.0,
    DateTime? timestamp,
  }) async {
    try {
      final pdf = pw.Document();

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          build: (_) => _buildReceiptContent(
            cartItems: cartItems,
            total: total,
            cash: cash,
            change: change,
            transactionId: transactionId,
            timestamp: timestamp ?? DateTime.now(),
            discount: discount,
          ),
        ),
      );

      final bytes = await pdf.save();

      await _saveAndOpenPdf(bytes, 'Receipt_$transactionId.pdf');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate PDF: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    }
  }

  // ── Ledger Report (from TransactionsScreen) ───────────────────────────────

  static Future<void> downloadLedgerReport(
    BuildContext context,
    List<SaleTransaction> transactions, {
    String? dateRangeLabel,
  }) async {
    if (transactions.isEmpty) return;

    try {
      final pdf = pw.Document(
        title: "Jimmy's Variety Store - Ledger Report",
        author: "Jimmy's Variety Store POS",
      );

      // ── Compute summary totals ────────────────────────────────────────
      final totalRevenue =
          transactions.fold<double>(0, (s, tx) => s + tx.total);
      final totalCogs =
          transactions.fold<double>(0, (s, tx) => s + tx.cogs);
      final totalProfit = totalRevenue - totalCogs;
      final totalItems = transactions.fold<int>(
          0, (s, tx) => s + tx.lines.fold(0, (a, l) => a + l.quantity));

      final cashTx =
          transactions.where((tx) => tx.paymentType == 'Cash').toList();
      final utangTx =
          transactions.where((tx) => tx.paymentType == 'Utang').toList();
      final cashTotal =
          cashTx.fold<double>(0, (s, tx) => s + tx.total);
      final utangTotal =
          utangTx.fold<double>(0, (s, tx) => s + tx.total);

      // ── Date range string ─────────────────────────────────────────────
      final earliest = transactions.last.timestamp;
      final latest = transactions.first.timestamp;
      final rangeStr = dateRangeLabel ??
          '${_dateFmtShort.format(earliest)} - ${_dateFmtShort.format(latest)}';

      // ── Define styles ─────────────────────────────────────────────────
      final headerStyle = pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      );

      final cellStyle = const pw.TextStyle(
        fontSize: 8,
        color: PdfColors.grey900,
      );

      // ── Build table rows ──────────────────────────────────────────────
      final tableHeaders = ['Date', 'Items Sold', 'Payment Type', 'Customer', 'Total'];

      final tableData = transactions.map((tx) {
        final itemNames = tx.lines
            .map((l) => '${l.productName} x${l.quantity}')
            .join(', ');
        return [
          '${_dateFmtShort.format(tx.timestamp)}\n${_timeFmtShort.format(tx.timestamp)}',
          itemNames,
          tx.paymentType,
          tx.customerName.isNotEmpty ? tx.customerName : '-',
          _formatCurrency(tx.total),
        ];
      }).toList();

      // ── Build PDF pages ───────────────────────────────────────────────
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          header: (context) => _buildReportHeader(rangeStr, context),
          footer: (context) => _buildReportFooter(context),
          build: (context) => [
            // ── Summary Cards ─────────────────────────────────────────
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _summaryItem('Total Transactions',
                      '${transactions.length}'),
                  _summaryItem('Total Items Sold', '$totalItems'),
                  _summaryItem('Cash Sales', _formatCurrency(cashTotal)),
                  _summaryItem('Utang Sales', _formatCurrency(utangTotal)),
                ],
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                  horizontal: 16, vertical: 12),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFE8F5E9),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _summaryItem('Total Revenue',
                      _formatCurrency(totalRevenue),
                      valueColor: const PdfColor.fromInt(0xFF007953)),
                  _summaryItem('Total COGS',
                      _formatCurrency(totalCogs),
                      valueColor: PdfColors.red700),
                  _summaryItem('Gross Profit',
                      _formatCurrency(totalProfit),
                      valueColor: const PdfColor.fromInt(0xFF007953)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // ── Transaction Table ─────────────────────────────────────
            pw.TableHelper.fromTextArray(
              context: context,
              headers: tableHeaders,
              data: tableData,
              border: pw.TableBorder.all(
                  color: PdfColors.grey300, width: 0.5),
              headerStyle: headerStyle,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF007953),
              ),
              headerAlignment: pw.Alignment.centerLeft,
              cellStyle: cellStyle,
              cellAlignment: pw.Alignment.centerLeft,
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.3),  // Date
                1: const pw.FlexColumnWidth(2.8),  // Items Sold
                2: const pw.FlexColumnWidth(1.0),  // Payment Type
                3: const pw.FlexColumnWidth(1.3),  // Customer
                4: const pw.FlexColumnWidth(1.1),  // Total
              },
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF9FAFB),
              ),
            ),

            pw.SizedBox(height: 16),

            // ── Grand Total row ───────────────────────────────────────
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                  horizontal: 16, vertical: 10),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFF007953),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'GRAND TOTAL (${transactions.length} transactions)',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                  pw.Text(
                    _formatCurrency(totalRevenue),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

      final bytes = await pdf.save();
      final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

      await _saveAndOpenPdf(bytes, 'Ledger_Report_$now.pdf');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate PDF: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    }
  }

  // ── Utang Statement (from UtangScreen) ────────────────────────────────────

  static Future<void> downloadUtangStatement(
    BuildContext context,
    Map<String, dynamic> utang,
  ) async {
    try {
      final name = utang['customer_name'] as String? ?? 'Unknown';
      final amount = (utang['total_amount'] as num?)?.toDouble() ?? 0;
      final summary = utang['items_summary'] as String? ?? 'No items recorded';
      final timestampStr = utang['timestamp'] as String?;
      final date = timestampStr != null ? DateTime.tryParse(timestampStr) : null;

      final pdf = pw.Document(
        title: 'Utang Statement — $name',
        author: "Jimmy's Variety Store POS",
      );

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Center(
                  child: pw.Text(
                    "Jimmy's Variety Store",
                    style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF007953)),
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.Text(
                    'UTANG STATEMENT',
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800),
                  ),
                ),
                pw.SizedBox(height: 32),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Customer Name:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                        pw.Text(name, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('Transaction Date:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                        pw.Text(date != null ? _dateFmt.format(date) : 'Unknown Date', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 24),
                _dashedDivider(),
                pw.SizedBox(height: 24),
                pw.Text('Items Summary:', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                pw.SizedBox(height: 8),
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF9FAFB),
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Text(summary, style: const pw.TextStyle(fontSize: 11, lineSpacing: 2)),
                ),
                pw.SizedBox(height: 32),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.Text('Total Amount Due: ', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                    pw.Text(_formatCurrency(amount), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFFDC2626))),
                  ],
                ),
                pw.Spacer(),
                pw.Center(
                  child: pw.Text(
                    'Please settle this account as soon as possible.\nThank you!',
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                  ),
                ),
              ],
            );
          },
        ),
      );

      final bytes = await pdf.save();
      final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final safeName = name.replaceAll(' ', '_');

      await _saveAndOpenPdf(bytes, 'UtangStatement_${safeName}_$now.pdf');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate Utang Statement: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    }
  }

  // ── Inventory Report ──────────────────────────────────────────────────────

  static Future<void> downloadInventoryReport(
    BuildContext context,
    List<Product> products,
  ) async {
    try {
      final pdf = pw.Document(
        title: "Jimmy's Variety Store - Inventory Report",
        author: "Jimmy's Variety Store POS",
      );

      final headerStyle = pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      );

      final cellStyle = const pw.TextStyle(
        fontSize: 8,
        color: PdfColors.grey900,
      );

      final tableHeaders = ['Item / Description', 'Category', 'Cost Price', 'Selling Price', 'Current Stock'];

      final sortedProducts = List<Product>.from(products)..sort((a, b) {
        final catA = a.category.trim().isEmpty ? 'Uncategorized' : a.category.trim();
        final catB = b.category.trim().isEmpty ? 'Uncategorized' : b.category.trim();
        final catCmp = catA.toLowerCase().compareTo(catB.toLowerCase());
        if (catCmp != 0) return catCmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      final tableData = sortedProducts.map((p) {
        return [
          p.name,
          p.category.isEmpty ? 'Uncategorized' : p.category,
          _formatCurrency(p.costPrice),
          _formatCurrency(p.sellingPrice),
          p.trackStock ? p.stock.toString() : 'Unlimited',
        ];
      }).toList();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          header: (context) => _buildReportHeader('All Current Inventory', context),
          footer: (context) => _buildReportFooter(context),
          build: (context) => [
            pw.Text(
              'INVENTORY REPORT',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF007953),
              ),
            ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              context: context,
              headers: tableHeaders,
              data: tableData,
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              headerStyle: headerStyle,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF007953),
              ),
              headerAlignment: pw.Alignment.centerLeft,
              cellStyle: cellStyle,
              cellAlignment: pw.Alignment.centerLeft,
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1.5),
                2: const pw.FlexColumnWidth(1.2),
                3: const pw.FlexColumnWidth(1.2),
                4: const pw.FlexColumnWidth(1.5),
              },
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF9FAFB),
              ),
            ),
          ],
        ),
      );

      final bytes = await pdf.save();
      final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

      await _saveAndOpenPdf(bytes, 'Inventory_Report_$now.pdf');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate PDF: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  REPORT HEADER & FOOTER
  // ════════════════════════════════════════════════════════════════════════════

  static pw.Widget _buildReportHeader(
      String dateRange, pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 20),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    "Jimmy's Variety Store",
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xFF007953),
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Transaction Ledger Report',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey800,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Date Range:',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey600,
                    ),
                  ),
                  pw.Text(
                    dateRange,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey900,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Generated: ${_dateFmt.format(DateTime.now())}',
                    style: const pw.TextStyle(
                      fontSize: 7,
                      color: PdfColors.grey500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(
            color: const PdfColor.fromInt(0xFF007953),
            thickness: 2,
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildReportFooter(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            "Jimmy's Variety Store POS System",
            style: const pw.TextStyle(
              fontSize: 7,
              color: PdfColors.grey400,
            ),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(
              fontSize: 7,
              color: PdfColors.grey400,
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  SUMMARY ITEM HELPER
  // ════════════════════════════════════════════════════════════════════════════

  static pw.Widget _summaryItem(
    String label,
    String value, {
    PdfColor valueColor = PdfColors.grey900,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(
            fontSize: 7,
            color: PdfColors.grey600,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  RECEIPT LAYOUT (kept for single receipt downloads)
  // ════════════════════════════════════════════════════════════════════════════

  static pw.Widget _buildReceiptContent({
    required List<CartItem> cartItems,
    required double total,
    required double cash,
    required double change,
    required String transactionId,
    required DateTime timestamp,
    double discount = 0.0,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        // ── Store header ──────────────────────────────────────────────
        pw.Center(
          child: pw.Text(
            "Jimmy's Variety Store",
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text(
            _dateFmt.format(timestamp),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.Text(
            transactionId,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ),
        pw.SizedBox(height: 16),

        // ── Dashed divider ────────────────────────────────────────────
        _dashedDivider(),
        pw.SizedBox(height: 16),

        // ── Items ─────────────────────────────────────────────────────
        ...cartItems.map((item) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Text(
                          item.product.name,
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Text(
                        _formatCurrency(item.subtotal),
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '${item.quantity} x ${_formatCurrency(item.product.sellingPrice)}',
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            )),

        // ── Dashed divider ────────────────────────────────────────────
        _dashedDivider(),
        pw.SizedBox(height: 16),

        // ── Totals (with discount if applied) ──────────────────────────
        if (discount > 0) ...[
          _totalRow('Subtotal', _formatCurrency(total + discount)),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Discount',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.red700,
                ),
              ),
              pw.Text(
                '- ${_formatCurrency(discount)}',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.red700,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
        ],
        _totalRow('Total', _formatCurrency(total), bold: true, fontSize: 14),
        pw.SizedBox(height: 6),
        _totalRow('Cash', _formatCurrency(cash)),
        pw.SizedBox(height: 4),
        _totalRow('Change', _formatCurrency(change), bold: true),

        pw.SizedBox(height: 24),

        // ── Footer ────────────────────────────────────────────────────
        pw.Center(
          child: pw.Text(
            'Thank you for your purchase!\nPlease come again.',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ),
      ],
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  static pw.Widget _dashedDivider() {
    return pw.Container(
      width: double.infinity,
      child: pw.Text(
        '- ' * 60,
        style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey400),
        maxLines: 1,
      ),
    );
  }

  static pw.Widget _totalRow(String label, String value,
      {bool bold = false, double fontSize = 12}) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: bold ? PdfColors.black : PdfColors.grey700,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: bold ? PdfColors.black : PdfColors.grey700,
          ),
        ),
      ],
    );
  }
}
