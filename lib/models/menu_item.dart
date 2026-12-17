class MenuItem {
  final String id;
  String name;
  double price;
  String category;

  MenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
  });

  MenuItem copyWith({
    String? id,
    String? name,
    double? price,
    String? category,
  }) {
    return MenuItem(
      id: id ?? this.id,
      name: name ?? this.name,
      price: price ?? this.price,
      category: category ?? this.category,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'category': category,
  };

  factory MenuItem.fromJson(Map<String, dynamic> json) => MenuItem(
    id: json['id'] as String,
    name: json['name'] as String,
    price: (json['price'] as num).toDouble(),
    category: json['category'] as String,
  );
}
