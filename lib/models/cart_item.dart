import 'product.dart';

/// Tracks whether the user chose retail or wholesale pricing.
enum PricingMode { retail, wholesale }

class CartItem {
  final Product product;
  final int quantity;
  final PricingMode pricingMode;

  const CartItem({
    required this.product,
    required this.quantity,
    this.pricingMode = PricingMode.retail,
  });

  /// Revenue subtotal for this line.
  /// Retail  → sellingPrice × qty
  /// Wholesale → wholesalePrice × qty  (price is per box)
  double get subtotal {
    if (pricingMode == PricingMode.wholesale && product.hasWholesale) {
      return product.wholesalePrice! * quantity;
    }
    return product.sellingPrice * quantity;
  }

  /// Cost subtotal for this line.
  /// Retail  → costPrice × qty
  /// Wholesale → costPrice × piecesPerBox × qty
  double get costSubtotal {
    if (pricingMode == PricingMode.wholesale && product.hasWholesale) {
      return product.costPrice * product.piecesPerBox! * quantity;
    }
    return product.costPrice * quantity;
  }

  /// How many individual pieces this cart line will deduct from stock.
  /// Retail  → qty
  /// Wholesale → qty × piecesPerBox
  int get stockDeduction {
    if (pricingMode == PricingMode.wholesale && product.hasWholesale) {
      return quantity * product.piecesPerBox!;
    }
    return quantity;
  }

  /// The display price per unit (per piece for retail, per box for wholesale).
  double get unitPrice {
    if (pricingMode == PricingMode.wholesale && product.hasWholesale) {
      return product.wholesalePrice!;
    }
    return product.sellingPrice;
  }

  CartItem copyWith({Product? product, int? quantity, PricingMode? pricingMode}) =>
      CartItem(
        product: product ?? this.product,
        quantity: quantity ?? this.quantity,
        pricingMode: pricingMode ?? this.pricingMode,
      );
}
