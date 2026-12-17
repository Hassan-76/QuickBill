class InventoryItem {
  final String id;
  final String menuItemId;
  final String itemName; // denormalized for display
  final String category; // denormalized for display
  final double price; // denormalized for display
  int currentStock;
  int lowStockThreshold;
  DateTime? lastRestockedAt;
  bool trackStock;

  InventoryItem({
    required this.id,
    required this.menuItemId,
    required this.itemName,
    required this.category,
    required this.price,
    this.currentStock = 0,
    this.lowStockThreshold = 5,
    this.lastRestockedAt,
    this.trackStock = true,
  });

  bool get isLowStock => trackStock && currentStock <= lowStockThreshold;
  bool get isOutOfStock => trackStock && currentStock <= 0;

  InventoryItem copyWith({
    String? id,
    String? menuItemId,
    String? itemName,
    String? category,
    double? price,
    int? currentStock,
    int? lowStockThreshold,
    DateTime? lastRestockedAt,
    bool? trackStock,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      menuItemId: menuItemId ?? this.menuItemId,
      itemName: itemName ?? this.itemName,
      category: category ?? this.category,
      price: price ?? this.price,
      currentStock: currentStock ?? this.currentStock,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      lastRestockedAt: lastRestockedAt ?? this.lastRestockedAt,
      trackStock: trackStock ?? this.trackStock,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'menuItemId': menuItemId,
    'itemName': itemName,
    'category': category,
    'price': price,
    'currentStock': currentStock,
    'lowStockThreshold': lowStockThreshold,
    'lastRestockedAt': lastRestockedAt?.toIso8601String(),
    'trackStock': trackStock ? 1 : 0,
  };

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
    id: json['id'] as String,
    menuItemId: json['menuItemId'] as String,
    itemName: json['itemName'] as String? ?? '',
    category: json['category'] as String? ?? '',
    price: (json['price'] as num?)?.toDouble() ?? 0.0,
    currentStock: (json['currentStock'] as num?)?.toInt() ?? 0,
    lowStockThreshold: (json['lowStockThreshold'] as num?)?.toInt() ?? 5,
    lastRestockedAt: json['lastRestockedAt'] != null &&
            json['lastRestockedAt'].toString().isNotEmpty
        ? DateTime.tryParse(json['lastRestockedAt'] as String)
        : null,
    trackStock: json['trackStock'] == 1 || json['trackStock'] == true,
  );
}
