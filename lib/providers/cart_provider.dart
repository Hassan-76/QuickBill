import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/order_service.dart';
import '../models/cart_item.dart';
import '../models/menu_item.dart';
import '../models/order_options.dart';
import '../models/receipt.dart';

class CartProvider with ChangeNotifier {
  final List<CartItem> _items = [];
  String _tableNumber = '';
  String _customerName = '';
  String _customerContact = '';
  String _customerAddress = '';
  String _orderType = OrderType.takeaway;

  double _taxRate = 0.0;
  double _serviceChargeRate = 0.0;
  double _discountAmount = 0.0;
  String _paymentMethod = PaymentMethod.cash;

  CartProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _taxRate = prefs.getDouble('cart_tax_rate') ?? 0.0;
    _serviceChargeRate = prefs.getDouble('cart_service_charge_rate') ?? 0.0;
    notifyListeners();
  }

  List<CartItem> get items => _items;
  String get tableNumber => _tableNumber;
  String get customerName => _customerName;
  String get customerContact => _customerContact;
  String get customerAddress => _customerAddress;
  String get orderType => _orderType;
  double get taxRate => _taxRate;
  double get serviceChargeRate => _serviceChargeRate;

  /// The discount as typed. It stays as entered while items are added, but
  /// only [discountAmount] is taken off the bill.
  double get enteredDiscount => _discountAmount;

  /// The discount given: never more than the bill itself.
  double get discountAmount => _discountAmount.clamp(
      0.0, subtotal + taxAmount + serviceChargeAmount).toDouble();
  String get paymentMethod => _paymentMethod;

  int get totalItemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => _items.fold(0.0, (sum, item) => sum + item.lineTotal);

  double get taxAmount => subtotal * (_taxRate / 100);
  double get serviceChargeAmount => subtotal * (_serviceChargeRate / 100);
  double get grandTotal =>
      (subtotal + taxAmount + serviceChargeAmount - discountAmount)
          .clamp(0, double.infinity);

  /// Adds one of [menuItem]. Stock never blocks a sale (ADR-002); callers
  /// warn about low stock with `stockShortfalls` instead.
  void addItem(MenuItem menuItem) {
    final existingIndex =
        _items.indexWhere((item) => item.menuItem.id == menuItem.id);
    if (existingIndex >= 0) {
      _items[existingIndex].quantity += 1;
    } else {
      _items.add(CartItem(menuItem: menuItem));
    }
    notifyListeners();
  }

  /// Adds one more of the cart line [id]. Returns false if it isn't in the
  /// cart.
  bool incrementItem(String id) {
    final index = _items.indexWhere((item) => item.menuItem.id == id);
    if (index < 0) return false;
    _items[index].quantity += 1;
    notifyListeners();
    return true;
  }

  void decrementItem(String id) {
    final index = _items.indexWhere((item) => item.menuItem.id == id);
    if (index >= 0) {
      if (_items[index].quantity > 1) {
        _items[index].quantity -= 1;
      } else {
        _items.removeAt(index);
      }
      notifyListeners();
    }
  }

  void removeItem(String id) {
    _items.removeWhere((item) => item.menuItem.id == id);
    notifyListeners();
  }

  void setTableNumber(String table) {
    _tableNumber = table;
    notifyListeners();
  }

  void setCustomerName(String name) {
    _customerName = name;
    notifyListeners();
  }

  void setCustomerContact(String contact) {
    _customerContact = contact;
    notifyListeners();
  }
  
  void setCustomerAddress(String address) {
    _customerAddress = address;
    notifyListeners();
  }

  void setOrderType(String type) {
    _orderType = type;
    if (_orderType != OrderType.dineIn) {
      _tableNumber = '';
    }
    // The address stays in the cart so switching back to Delivery keeps it;
    // [generateReceipt] leaves it off every other order type.
    notifyListeners();
  }

  /// Dine-in orders must name a table before checkout.
  bool get needsTable =>
      _orderType == OrderType.dineIn && _tableNumber.trim().isEmpty;

  void setTaxRate(double rate) {
    if (rate < 0) rate = 0;
    _taxRate = rate;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) => prefs.setDouble('cart_tax_rate', rate));
  }

  void setServiceChargeRate(double rate) {
    if (rate < 0) rate = 0;
    _serviceChargeRate = rate;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) => prefs.setDouble('cart_service_charge_rate', rate));
  }

  void setDiscountAmount(double amount) {
    _discountAmount = amount < 0 ? 0 : amount;
    notifyListeners();
  }

  void setPaymentMethod(String method) {
    _paymentMethod = method;
    notifyListeners();
  }

  void clearCart() {
    _items.clear();
    _tableNumber = '';
    _customerName = '';
    _customerContact = '';
    _customerAddress = '';
    _orderType = OrderType.takeaway;
    _discountAmount = 0.0;
    _paymentMethod = PaymentMethod.cash;
    notifyListeners();
  }

  Receipt generateReceipt() {
    return Receipt(
      id: OrderService.newReceiptId(),
      dateTime: DateTime.now(),
      tableNumber: _orderType == OrderType.dineIn && _tableNumber.trim().isNotEmpty
          ? _tableNumber.trim()
          : kNoTable,
      // Deep copy so later cart or menu edits can't alter a placed order.
      items: _items
          .map((i) =>
              CartItem(menuItem: i.menuItem.copyWith(), quantity: i.quantity))
          .toList(),
      subtotal: subtotal,
      taxRate: _taxRate,
      taxAmount: taxAmount,
      serviceChargeRate: _serviceChargeRate,
      serviceChargeAmount: serviceChargeAmount,
      discountAmount: discountAmount,
      grandTotal: grandTotal,
      paymentMethod: _paymentMethod,
      customerName: _customerName,
      customerContact: _customerContact,
      customerAddress:
          _orderType == OrderType.delivery ? _customerAddress.trim() : '',
      orderType: _orderType,
    );
  }
}
