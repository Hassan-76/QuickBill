import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../providers/kitchen_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/menu_provider.dart';
import '../widgets/order_panel.dart';
import 'database_error_screen.dart';
import 'menu_screen.dart';
import 'bill_screen.dart';
import 'kitchen_screen.dart';
import 'history_screen.dart';
import 'manage_menu_screen.dart';
import 'ask_screen.dart';
import 'cart_screen.dart';
import '../services/pin_service.dart';
import '../widgets/pin_dialog.dart';
import '../license_service.dart';
import '../utils/restaurant_theme.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.restaurantName});
  final String restaurantName;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  final PinService _pinService = PinService();
  final LicenseService _licenseService = LicenseService();

  static const List<NavigationDestination> _destinations = [
    NavigationDestination(
        icon: Icon(Icons.restaurant_menu_outlined),
        selectedIcon: Icon(Icons.restaurant_menu),
        label: 'Menu'),
    NavigationDestination(
        icon: Icon(Icons.point_of_sale_outlined),
        selectedIcon: Icon(Icons.point_of_sale),
        label: 'Checkout'),
    NavigationDestination(
        icon: Icon(Icons.soup_kitchen_outlined),
        selectedIcon: Icon(Icons.soup_kitchen),
        label: 'Kitchen'),
    NavigationDestination(
        icon: Icon(Icons.receipt_long_outlined),
        selectedIcon: Icon(Icons.receipt_long),
        label: 'History'),
    NavigationDestination(
        icon: Icon(Icons.tune_outlined),
        selectedIcon: Icon(Icons.tune),
        label: 'Manage'),
    NavigationDestination(
        icon: Icon(Icons.auto_awesome_outlined),
        selectedIcon: Icon(Icons.auto_awesome),
        label: 'Ask'),
  ];

  // Extra license check point #1 — runs when opening Inventory or Manage.
  Future<bool> _reCheckLicense() async {
    final status = await _licenseService.checkSavedLicense();
    if (!status.isValid && mounted) {
      Navigator.of(context).pushReplacementNamed('/activate');
      return false;
    }
    return true;
  }

  Future<void> _onTabSelected(int index) async {
    // Kitchen (2), Manage (4) and Ask (5) require a valid licence & Admin PIN
    if (index == 2 || index == 4 || index == 5) {
      if (!await _reCheckLicense()) return;

      if (await _pinService.isPinSet()) {
        if (!mounted) return;
        final success =
            await PinDialog.show(context, title: 'Admin PIN Required');
        if (!success) return;
      }
    }

    if (!mounted) return;
    setState(() => _selectedIndex = index);
  }

  Future<void> _reloadData() async {
    final menu = context.read<MenuProvider>();
    final kitchen = context.read<KitchenProvider>();
    final inventory = context.read<InventoryProvider>();
    await menu.reload();
    if (menu.loadError != null) return;
    await kitchen.reload();
    await inventory.loadInventory();
  }

  Widget _body() {
    switch (_selectedIndex) {
      case 0:
        return const MenuScreen();
      case 1:
        return BillScreen(restaurantName: widget.restaurantName);
      case 2:
        return const KitchenScreen();
      case 3:
        return HistoryScreen(restaurantName: widget.restaurantName);
      case 4:
        return const ManageMenuScreen();
      case 5:
        return AskScreen(restaurantName: widget.restaurantName);
      default:
        return const MenuScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    if (menu.loadError != null && menu.items.isEmpty) {
      return DatabaseErrorScreen(error: menu.loadError!, onRetry: _reloadData);
    }
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 900;
    final cs = Theme.of(context).colorScheme;

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            // Navigation rail
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _onTabSelected,
              labelType: NavigationRailLabelType.all,
              minWidth: 84,
              groupAlignment: -0.85,
              leading: Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: RestaurantTheme.brandGradient,
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: RestaurantTheme.brand.withValues(alpha: 0.5),
                            blurRadius: 18,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.restaurant,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(height: 6),
                    Text('QuickBill',
                        style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface)),
                  ],
                ),
              ),
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon,
                    label: Text(d.label),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                  ),
              ],
            ),

            VerticalDivider(thickness: 1, width: 1, color: cs.outlineVariant),

            // Main content, with a soft warm glow from the top-left corner.
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-1.0, -1.1),
                    radius: 1.3,
                    colors: [
                      RestaurantTheme.brand.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.13 : 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Column(
                children: [
                  // Top bar: screen title, restaurant, date and time
                  Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    decoration: BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: cs.outlineVariant)),
                    ),
                    child: Row(
                      children: [
                        Text(
                          _getTitle(),
                          style: GoogleFonts.outfit(
                              fontSize: 22, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Text(
                            widget.restaurantName,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: cs.onSurfaceVariant),
                          ),
                        ),
                        const Spacer(),
                        const _Clock(),
                      ],
                    ),
                  ),
                  Expanded(child: _body()),
                ],
              ),
              ),
            ),

            // Persistent order panel (only on menu and checkout tabs)
            if (_selectedIndex <= 1)
              OrderPanel(
                showCheckoutButton: _selectedIndex == 0,
                onProceedToCheckout: () =>
                    setState(() => _selectedIndex = 1),
              ),
          ],
        ),
      );
    }

    // Narrow layout (mobile / tablet)
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.restaurantName,
            style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
        actions: [
          Consumer<CartProvider>(
            builder: (context, cart, child) {
              return IconButton(
                icon: Badge(
                  isLabelVisible: cart.totalItemCount > 0,
                  label: Text('${cart.totalItemCount}'),
                  child: const Icon(Icons.shopping_cart),
                ),
                onPressed: () {
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => CartScreen(restaurantName: widget.restaurantName)));
                },
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _body(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onTabSelected,
        destinations: _destinations,
      ),
    );
  }

  String _getTitle() {
    switch (_selectedIndex) {
      case 0:
        return 'Menu';
      case 1:
        return 'Checkout';
      case 2:
        return 'Kitchen';
      case 3:
        return 'Order History';
      case 4:
        return 'Manage Menu';
      case 5:
        return 'Ask your restaurant';
      default:
        return 'QuickBill';
    }
  }
}

/// Date and time for the counter, updated every 20 seconds.
class _Clock extends StatefulWidget {
  const _Clock();
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  /// Wakes just after each minute starts, so the time (and the date at
  /// midnight) changes when it should, not up to 20 s late.
  void _scheduleTick() {
    final now = DateTime.now();
    final untilNextMinute = Duration(
        milliseconds: 60000 - (now.second * 1000 + now.millisecond) + 50);
    _timer = Timer(untilNextMinute, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final time = '$h:${_now.minute.toString().padLeft(2, '0')} ${_now.hour < 12 ? 'AM' : 'PM'}';
    final date = '${_days[_now.weekday - 1]}, ${_now.day} ${_months[_now.month - 1]}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.calendar_today_outlined, size: 15, color: cs.onSurfaceVariant),
        const SizedBox(width: 6),
        Text(date,
            style: GoogleFonts.inter(fontSize: 13, color: cs.onSurfaceVariant)),
        const SizedBox(width: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(time,
              style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ],
    );
  }
}
