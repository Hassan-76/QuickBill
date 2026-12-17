import 'cart_item.dart';
import 'menu_item.dart';

class Receipt {
  final String id;
  final DateTime dateTime;
  final String tableNumber;
  final List<CartItem> items;
  final double subtotal;
  final double taxRate;
  final double taxAmount;
  final double serviceChargeRate;
  final double serviceChargeAmount;
  final double discountAmount;
  final double grandTotal;
  final String paymentMethod;
  final String customerName;
  final String customerContact;
  final String customerAddress;
  final String orderType;

  Receipt({
    required this.id,
    required this.dateTime,
    required this.tableNumber,
    required this.items,
    required this.subtotal,
    required this.taxRate,
    required this.taxAmount,
    required this.serviceChargeRate,
    required this.serviceChargeAmount,
    required this.discountAmount,
    required this.grandTotal,
    required this.paymentMethod,
    this.customerName = '',
    this.customerContact = '',
    this.customerAddress = '',
    this.orderType = 'Takeaway',
  });

  /// The same receipt with a different [newId] (used when an ID is taken).
  Receipt withId(String newId) => Receipt(
        id: newId,
        dateTime: dateTime,
        tableNumber: tableNumber,
        items: items,
        subtotal: subtotal,
        taxRate: taxRate,
        taxAmount: taxAmount,
        serviceChargeRate: serviceChargeRate,
        serviceChargeAmount: serviceChargeAmount,
        discountAmount: discountAmount,
        grandTotal: grandTotal,
        paymentMethod: paymentMethod,
        customerName: customerName,
        customerContact: customerContact,
        customerAddress: customerAddress,
        orderType: orderType,
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'dateTime': dateTime.toIso8601String(),
      'tableNumber': tableNumber,
      'items': items.map((e) => {
        'id': e.menuItem.id,
        'name': e.menuItem.name,
        'price': e.menuItem.price,
        'category': e.menuItem.category,
        'quantity': e.quantity,
        'itemType': e.menuItem.itemType,
      }).toList(),
      'subtotal': subtotal,
      'taxRate': taxRate,
      'taxAmount': taxAmount,
      'serviceChargeRate': serviceChargeRate,
      'serviceChargeAmount': serviceChargeAmount,
      'discountAmount': discountAmount,
      'grandTotal': grandTotal,
      'paymentMethod': paymentMethod,
      'customerName': customerName,
      'customerContact': customerContact,
      'customerAddress': customerAddress,
      'orderType': orderType,
    };
  }

  factory Receipt.fromJson(Map<String, dynamic> json) {
    return Receipt(
      id: json['id'],
      dateTime: DateTime.parse(json['dateTime']),
      tableNumber: json['tableNumber'],
      items: (json['items'] as List).map((item) {
        return CartItem(
          menuItem: MenuItem(
            id: item['id'],
            name: item['name'],
            price: (item['price'] as num).toDouble(),
            category: item['category'],
            itemType: item['itemType'] ?? MenuItemType.dish,
          ),
          quantity: item['quantity'],
        );
      }).toList(),
      subtotal: (json['subtotal'] as num).toDouble(),
      taxRate: (json['taxRate'] as num).toDouble(),
      taxAmount: (json['taxAmount'] as num).toDouble(),
      serviceChargeRate: (json['serviceChargeRate'] as num).toDouble(),
      serviceChargeAmount: (json['serviceChargeAmount'] as num).toDouble(),
      discountAmount: (json['discountAmount'] as num).toDouble(),
      grandTotal: (json['grandTotal'] as num).toDouble(),
      paymentMethod: json['paymentMethod'],
      customerName: json['customerName'] ?? '',
      customerContact: json['customerContact'] ?? '',
      customerAddress: json['customerAddress'] ?? '',
      orderType: json['orderType'] ?? 'Takeaway',
    );
  }
}
