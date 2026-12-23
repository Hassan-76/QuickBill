/// Units an ingredient can be counted in. Recipe quantities use the
/// ingredient's own unit; only changing an ingredient's unit converts.
class IngredientUnit {
  static const String kg = 'kg';
  static const String g = 'g';
  static const String litre = 'L';
  static const String ml = 'ml';
  static const String pcs = 'pcs';

  static const List<String> all = [kg, g, litre, ml, pcs];

  /// How many [to] are in one [from] (kg to g is 1000), or null if the two
  /// measure different things.
  static double? factor(String from, String to) => from == to
      ? 1
      : switch ((from, to)) {
          (kg, g) || (litre, ml) => 1000,
          (g, kg) || (ml, litre) => 0.001,
          _ => null,
        };
}

/// A raw ingredient the kitchen keeps in stock (chicken, rice, buns...).
class Ingredient {
  final String id;
  final String name;
  final String unit;

  /// Can go negative: a sale is never blocked (ADR-002), so a negative count
  /// shows the kitchen used more than was recorded.
  final double currentStock;
  final double lowStockThreshold;

  /// Rs per [unit]. Null means unknown.
  final double? costPerUnit;
  final DateTime? lastRestockedAt;

  const Ingredient({
    required this.id,
    required this.name,
    required this.unit,
    this.currentStock = 0,
    this.lowStockThreshold = 0,
    this.costPerUnit,
    this.lastRestockedAt,
  });

  bool get isLow => currentStock <= lowStockThreshold;
  bool get isOut => currentStock <= 0;

  factory Ingredient.fromRow(Map<String, Object?> r) => Ingredient(
        id: r['id'] as String,
        name: r['name'] as String,
        unit: r['unit'] as String,
        currentStock: (r['current_stock'] as num?)?.toDouble() ?? 0,
        lowStockThreshold: (r['low_stock_threshold'] as num?)?.toDouble() ?? 0,
        costPerUnit: (r['cost_per_unit'] as num?)?.toDouble(),
        lastRestockedAt: r['last_restocked_at'] == null
            ? null
            : DateTime.tryParse(r['last_restocked_at'] as String),
      );
}

/// One line of a dish's recipe: [quantity] of an ingredient (in its unit)
/// used per one dish sold.
class RecipeLine {
  final String menuItemId;
  final String ingredientId;
  final double quantity;

  const RecipeLine({
    required this.menuItemId,
    required this.ingredientId,
    required this.quantity,
  });

  factory RecipeLine.fromRow(Map<String, Object?> r) => RecipeLine(
        menuItemId: r['menu_item_id'] as String,
        ingredientId: r['ingredient_id'] as String,
        quantity: (r['quantity'] as num).toDouble(),
      );
}

/// One item inside a deal: [quantity] of [menuItemId] per one deal sold.
class DealComponent {
  final String dealId;
  final String menuItemId;
  final int quantity;

  const DealComponent({
    required this.dealId,
    required this.menuItemId,
    required this.quantity,
  });

  factory DealComponent.fromRow(Map<String, Object?> r) => DealComponent(
        dealId: r['deal_id'] as String,
        menuItemId: r['menu_item_id'] as String,
        quantity: (r['quantity'] as num).toInt(),
      );
}

/// A movement of ingredient stock, from the shared `stock_transactions`
/// ledger (rows with item_kind = 'ingredient').
class IngredientTransaction {
  final String id;
  final String ingredientId;
  final String type; // restock | sale | adjustment | waste
  final double quantity; // + added, - used
  final double previousStock;
  final double newStock;
  final String note;
  final String? orderId;
  final DateTime createdAt;

  const IngredientTransaction({
    required this.id,
    required this.ingredientId,
    required this.type,
    required this.quantity,
    required this.previousStock,
    required this.newStock,
    required this.note,
    required this.orderId,
    required this.createdAt,
  });

  factory IngredientTransaction.fromRow(Map<String, Object?> r) =>
      IngredientTransaction(
        id: r['id'] as String,
        ingredientId: r['inventoryId'] as String,
        type: r['type'] as String,
        quantity: (r['quantity'] as num).toDouble(),
        previousStock: (r['previousStock'] as num).toDouble(),
        newStock: (r['newStock'] as num).toDouble(),
        note: r['note'] as String? ?? '',
        orderId: r['order_id'] as String?,
        createdAt: DateTime.parse(r['createdAt'] as String),
      );
}
