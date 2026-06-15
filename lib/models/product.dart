enum UnitType { piece, pack, bottle, sachet, kilogram, gram, liter, milliliter, box, other }

UnitType unitTypeFromName(String name) =>
    UnitType.values.firstWhere((u) => u.name == name, orElse: () => UnitType.piece);

class Product {
  final int? id;
  final String barcode;
  final String name;
  final String category;
  final double costPrice;
  final double sellingPrice;
  final double stock;
  final UnitType unitType;
  final double lowStockAlert;
  final bool trackStock;
  final double? wholesalePrice;
  final int? piecesPerBox;

  const Product({
    this.id,
    required this.barcode,
    required this.name,
    required this.category,
    required this.costPrice,
    required this.sellingPrice,
    required this.stock,
    required this.unitType,
    this.lowStockAlert = 5.0,
    this.trackStock = true,
    this.wholesalePrice,
    this.piecesPerBox,
  });

  /// True when the product has valid wholesale pricing configured.
  bool get hasWholesale =>
      wholesalePrice != null && piecesPerBox != null && piecesPerBox! > 0;

  Product copyWith({
    int? id,
    String? barcode,
    String? name,
    String? category,
    double? costPrice,
    double? sellingPrice,
    double? stock,
    UnitType? unitType,
    double? lowStockAlert,
    bool? trackStock,
    double? Function()? wholesalePrice,
    int? Function()? piecesPerBox,
  }) {
    return Product(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      category: category ?? this.category,
      costPrice: costPrice ?? this.costPrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      stock: stock ?? this.stock,
      unitType: unitType ?? this.unitType,
      lowStockAlert: lowStockAlert ?? this.lowStockAlert,
      trackStock: trackStock ?? this.trackStock,
      wholesalePrice: wholesalePrice != null ? wholesalePrice() : this.wholesalePrice,
      piecesPerBox: piecesPerBox != null ? piecesPerBox() : this.piecesPerBox,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'barcode': barcode,
        'name': name,
        'category': category,
        'cost_price': costPrice,
        'selling_price': sellingPrice,
        'stock': stock,
        'unit_type': unitType.name,
        'low_stock_alert': lowStockAlert,
        'track_stock': trackStock ? 1 : 0,
        'wholesale_price': wholesalePrice,
        'pieces_per_box': piecesPerBox,
      };

  factory Product.fromMap(Map<String, Object?> m) {
    return Product(
      id: m['id'] as int?,
      barcode: m['barcode'] as String,
      name: m['name'] as String,
      category: m['category'] as String? ?? '',
      costPrice: (m['cost_price'] as num).toDouble(),
      sellingPrice: (m['selling_price'] as num).toDouble(),
      stock: (m['stock'] as num).toDouble(),
      unitType: unitTypeFromName(m['unit_type'] as String? ?? 'piece'),
      lowStockAlert: (m['low_stock_alert'] as num?)?.toDouble() ?? 5.0,
      trackStock: (m['track_stock'] as int? ?? 1) == 1,
      wholesalePrice: (m['wholesale_price'] as num?)?.toDouble(),
      piecesPerBox: m['pieces_per_box'] as int?,
    );
  }
}

/// Unit breakdown helper: convert N bulk units of [bulk] into [piecesPerBulk]
/// units of [child]. Returns updated copies of both products.
/// Example: break 1 pack of 10 sachets -> bulk.stock -= 1; child.stock += 10.
class UnitConversion {
  static (Product bulkAfter, Product childAfter) breakDown({
    required Product bulk,
    required Product child,
    required int bulkQuantity,
    required int piecesPerBulk,
  }) {
    if (bulkQuantity <= 0 || piecesPerBulk <= 0) {
      throw ArgumentError('Quantities must be positive');
    }
    if (bulk.stock < bulkQuantity) {
      throw StateError('Not enough bulk stock to break down');
    }
    return (
      bulk.copyWith(stock: bulk.stock - bulkQuantity),
      child.copyWith(stock: child.stock + (bulkQuantity * piecesPerBulk)),
    );
  }
}
