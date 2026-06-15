class SaleLine {
  final int? id;
  final int? transactionId;
  final int productId;
  final String productName;
  final int quantity;
  final double sellingPrice;
  final double costPrice;

  const SaleLine({
    this.id,
    this.transactionId,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.sellingPrice,
    required this.costPrice,
  });

  double get revenue => sellingPrice * quantity;
  double get cogs => costPrice * quantity;

  Map<String, Object?> toMap() => {
        'id': id,
        'transaction_id': transactionId,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'selling_price': sellingPrice,
        'cost_price': costPrice,
      };

  factory SaleLine.fromMap(Map<String, Object?> m) => SaleLine(
        id: m['id'] as int?,
        transactionId: m['transaction_id'] as int?,
        productId: m['product_id'] as int,
        productName: m['product_name'] as String,
        quantity: m['quantity'] as int,
        sellingPrice: (m['selling_price'] as num).toDouble(),
        costPrice: (m['cost_price'] as num).toDouble(),
      );
}

class SaleTransaction {
  final int? id;
  final DateTime timestamp;
  final double total;
  final double cogs;
  final String paymentType;   // 'Cash' or 'Utang'
  final String customerName;  // non-empty when paymentType == 'Utang'
  final double amountPaid;
  final double change;
  final double discount;
  final List<SaleLine> lines;

  const SaleTransaction({
    this.id,
    required this.timestamp,
    required this.total,
    required this.cogs,
    this.paymentType = 'Cash',
    this.customerName = '',
    this.amountPaid = 0.0,
    this.change = 0.0,
    this.discount = 0.0,
    required this.lines,
  });

  double get grossProfit => total - cogs;

  Map<String, Object?> toMap() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'total': total,
        'cogs': cogs,
        'payment_type': paymentType,
        'customer_name': customerName,
        'amount_paid': amountPaid,
        'change': change,
        'discount': discount,
      };

  factory SaleTransaction.fromMap(Map<String, Object?> m, List<SaleLine> lines) {
    final total = (m['total'] as num).toDouble();
    return SaleTransaction(
      id: m['id'] as int?,
      timestamp: DateTime.parse(m['timestamp'] as String),
      total: total,
      cogs: (m['cogs'] as num).toDouble(),
      paymentType: (m['payment_type'] as String?) ?? 'Cash',
      customerName: (m['customer_name'] as String?) ?? '',
      amountPaid: (m['amount_paid'] as num?)?.toDouble() ?? total,
      change: (m['change'] as num?)?.toDouble() ?? 0.0,
      discount: (m['discount'] as num?)?.toDouble() ?? 0.0,
      lines: lines,
    );
  }
}
