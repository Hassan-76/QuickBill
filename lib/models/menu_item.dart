/// Kinds of menu item.
class MenuItemType {
  /// Made in the kitchen (may have a recipe) or sold as-is.
  static const String dish = 'dish';

  /// A bundle of other items at a set price (see `deal_items`).
  static const String deal = 'deal';
}

class MenuItem {
  final String id;
  String name;
  double price;
  String category;

  /// What one costs the restaurant to make, entered by the owner. Null means
  /// "use the recipe cost" (see `KitchenRepository.effectiveCosts`).
  double? cost;

  /// [MenuItemType.dish] or [MenuItemType.deal].
  String itemType;

  MenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
    this.cost,
    this.itemType = MenuItemType.dish,
  });

  bool get isDeal => itemType == MenuItemType.deal;

  MenuItem copyWith({
    String? id,
    String? name,
    double? price,
    String? category,
    double? cost,
    String? itemType,
  }) {
    return MenuItem(
      id: id ?? this.id,
      name: name ?? this.name,
      price: price ?? this.price,
      category: category ?? this.category,
      cost: cost ?? this.cost,
      itemType: itemType ?? this.itemType,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'category': category,
    if (cost != null) 'cost': cost,
    'itemType': itemType,
  };

  factory MenuItem.fromJson(Map<String, dynamic> json) => MenuItem(
    id: json['id'].toString(),
    name: json['name'] as String,
    price: (json['price'] as num).toDouble(),
    category: json['category'] as String,
    cost: (json['cost'] as num?)?.toDouble(),
    itemType: json['itemType'] as String? ?? MenuItemType.dish,
  );

  /// From a `menu_items` row.
  factory MenuItem.fromRow(Map<String, Object?> row) => MenuItem(
    id: row['id'] as String,
    name: row['name'] as String,
    price: (row['price'] as num).toDouble(),
    category: row['category'] as String,
    cost: (row['cost'] as num?)?.toDouble(),
    itemType: row['item_type'] as String? ?? MenuItemType.dish,
  );
}
