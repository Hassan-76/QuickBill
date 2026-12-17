/// Order types and payment methods, stored as plain strings in the `orders`
/// table. Keep these values stable: history, reports and the AI tools group
/// by them.
class OrderType {
  static const String dineIn = 'Dine-in';
  static const String takeaway = 'Takeaway';
  static const String delivery = 'Delivery';

  static const List<String> all = [dineIn, takeaway, delivery];
}

class PaymentMethod {
  static const String cash = 'Cash';
  static const String card = 'Card';

  /// JazzCash, Easypaisa, Raast or a bank transfer.
  static const String online = 'Online transfer';

  static const List<String> all = [cash, card, online];
}

/// Value stored in `orders.tableNumber` when the order has no table.
const String kNoTable = 'N/A';

/// "Table 5" for dine-in orders with a table, otherwise null.
String? tableLabel(String orderType, String tableNumber) {
  if (orderType != OrderType.dineIn) return null;
  if (tableNumber.isEmpty || tableNumber == kNoTable) return null;
  return 'Table $tableNumber';
}
