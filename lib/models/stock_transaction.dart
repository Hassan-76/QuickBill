class StockTransaction {
  final String id;
  final String inventoryId;
  final String menuItemId;
  final String type; // 'restock', 'sale', 'adjustment', 'return'
  final int quantity; // positive for additions, negative for deductions
  final int previousStock;
  final int newStock;
  final String note;
  final DateTime createdAt;

  StockTransaction({
    required this.id,
    required this.inventoryId,
    required this.menuItemId,
    required this.type,
    required this.quantity,
    required this.previousStock,
    required this.newStock,
    this.note = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'inventoryId': inventoryId,
    'menuItemId': menuItemId,
    'type': type,
    'quantity': quantity,
    'previousStock': previousStock,
    'newStock': newStock,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
  };

  factory StockTransaction.fromJson(Map<String, dynamic> json) =>
      StockTransaction(
        id: json['id'] as String,
        inventoryId: json['inventoryId'] as String,
        menuItemId: json['menuItemId'] as String,
        type: json['type'] as String,
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
        previousStock: (json['previousStock'] as num?)?.toInt() ?? 0,
        newStock: (json['newStock'] as num?)?.toInt() ?? 0,
        note: json['note'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
