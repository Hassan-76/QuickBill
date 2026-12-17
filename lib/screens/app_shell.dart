import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../widgets/order_panel.dart';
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
    NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Menu'),
    NavigationDestination(icon: Icon(Icons.point_of_sale), label: 'Checkout'),
    NavigationDestination(
        icon: Icon(Icons.soup_kitchen_outlined), label: 'Kitchen'),
    NavigationDestination(icon: Icon(Icons.history), label: 'History'),
    NavigationDestination(icon: Icon(Icons.tune), label: 'Manage'),
    NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), label: 'Ask'),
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

    setState(() => _selectedIndex = index);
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
              backgroundColor: cs.surfaceContainerLow,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: RestaurantTheme.buttonGradient,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: RestaurantTheme.brand.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.restaurant_menu,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(height: 6),
                    Text('QuickBill',
                        style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: cs.primary)),
                    const SizedBox(height: 2),
                    // Restaurant name badge
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 72),
                      child: Text(
                        widget.restaurantName,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 9,
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              destinations: const [
                NavigationRailDestination(
                    icon: Icon(Icons.restaurant_menu),
                    label: Text('Menu')),
                NavigationRailDestination(
                    icon: Icon(Icons.point_of_sale),
                    label: Text('Checkout')),
                NavigationRailDestination(
                    icon: Icon(Icons.soup_kitchen_outlined),
                    label: Text('Kitchen')),
                NavigationRailDestination(
                    icon: Icon(Icons.history), label: Text('History')),
                NavigationRailDestination(
                    icon: Icon(Icons.tune), label: Text('Manage')),
                NavigationRailDestination(
                    icon: Icon(Icons.auto_awesome_outlined),
                    label: Text('Ask')),
              ],
            ),

            // Divider
            VerticalDivider(thickness: 1, width: 1, color: cs.outlineVariant),

            // Main content
            Expanded(
              child: Column(
                children: [
                  // Top bar
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      border: Border(
                          bottom: BorderSide(
                              color: cs.outlineVariant, width: 1)),
                    ),
                    child: Row(
                      children: [
                        Text(
                          _getTitle(),
                          style: GoogleFonts.outfit(
                              fontSize: 22, fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: cs.primary.withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.workspace_premium,
                                  size: 14, color: cs.primary),
                              const SizedBox(width: 4),
                              Text(
                                widget.restaurantName,
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: _body()),
                ],
              ),
            ),

            // Persistent order panel (only on menu and checkout tabs)
            if (_selectedIndex <= 1)
              OrderPanel(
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
