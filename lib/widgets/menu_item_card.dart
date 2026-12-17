import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/menu_item.dart';
import '../providers/cart_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/restaurant_theme.dart';
import '../utils/menu_icons.dart';

class MenuItemCard extends StatefulWidget {
  final MenuItem item;
  final bool gridMode;

  const MenuItemCard({super.key, required this.item, this.gridMode = false});

  @override
  State<MenuItemCard> createState() => _MenuItemCardState();
}

class _MenuItemCardState extends State<MenuItemCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleAdd({
    required bool isTracked,
    required bool isOutOfStock,
    required int currentStock,
  }) {
    _controller.forward().then((_) => _controller.reverse());
    ScaffoldMessenger.of(context).clearSnackBars();

    // Stock never blocks a sale (ADR-002): add, then warn if the count is short.
    final cart = context.read<CartProvider>()..addItem(widget.item);
    final inCart = cart.items
        .firstWhere((i) => i.menuItem.id == widget.item.id)
        .quantity;
    if (isTracked && inCart > currentStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.item.name} added — stock count shows $currentStock',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.amber.shade900,
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.item.name} added'),
        duration: const Duration(milliseconds: 800),
        behavior: SnackBarBehavior.floating,
        width: 200,
      ),
    );
  }

  Widget _buildStockBadge(
      bool isTracked, bool isOutOfStock, bool isLowStock, int stock) {
    if (!isTracked) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: Colors.grey.withValues(alpha: 0.4), width: 0.8),
        ),
        child: Text(
          'Untracked',
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade400,
          ),
        ),
      );
    }
    if (isOutOfStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          gradient: RestaurantTheme.outOfStockGradient,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: Colors.red.withValues(alpha: 0.4), width: 0.8),
        ),
        child: Text(
          'Out of Stock',
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFFFA4A9),
          ),
        ),
      );
    }
    if (isLowStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          gradient: RestaurantTheme.lowStockGradient,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: Colors.amber.withValues(alpha: 0.45), width: 0.8),
        ),
        child: Text(
          '$stock left',
          style: GoogleFonts.inter(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFFFCC80),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currencySymbol = context.watch<SettingsProvider>().currencySymbol;
    final invProvider = context.watch<InventoryProvider>();
    final inv = invProvider.getItemByMenuItemId(widget.item.id);

    final isTracked = inv != null && inv.trackStock;
    final isOutOfStock = isTracked && inv.isOutOfStock;
    final isLowStock = isTracked && inv.isLowStock && !isOutOfStock;
    final currentStock = inv?.currentStock ?? 0;

    // Stock never blocks a sale (ADR-002). The badge shows low or out of
    // stock; the button stays enabled.
    const buttonText = 'Add to Order';
    const buttonIcon = Icons.add;
    const Color buttonFg = Colors.white;
    const Gradient buttonGradient = RestaurantTheme.buttonGradient;

    if (widget.gridMode) {
      final inOrder = context.select<CartProvider, int>((c) {
        for (final i in c.items) {
          if (i.menuItem.id == widget.item.id) return i.quantity;
        }
        return 0;
      });
      void add() => _handleAdd(
            isTracked: isTracked,
            isOutOfStock: isOutOfStock,
            currentStock: currentStock,
          );
      final radius = BorderRadius.circular(RestaurantTheme.radius);
      return ScaleTransition(
        scale: _scaleAnimation,
        child: Material(
          color: cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: inOrder > 0 ? cs.primary : cs.outlineVariant,
              width: inOrder > 0 ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: add,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          getMenuItemIcon(widget.item.name, widget.item.category),
                          size: 22,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                      const Spacer(),
                      if (inOrder > 0)
                        Container(
                          key: Key('inOrder_${widget.item.id}'),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('×$inOrder',
                              style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onPrimary)),
                        )
                      else if (isOutOfStock || isLowStock)
                        _buildStockBadge(isTracked, isOutOfStock, isLowStock, currentStock),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Text(
                      widget.item.name,
                      style: GoogleFonts.outfit(
                          fontSize: 15, fontWeight: FontWeight.w600, height: 1.2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (inOrder > 0 && (isOutOfStock || isLowStock)) ...[
                    _buildStockBadge(isTracked, isOutOfStock, isLowStock, currentStock),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '$currencySymbol${widget.item.price == widget.item.price.roundToDouble() ? widget.item.price.toStringAsFixed(0) : widget.item.price.toStringAsFixed(2)}',
                            maxLines: 1,
                            style: GoogleFonts.outfit(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ),
                      ),
                      Tooltip(
                        message: buttonText,
                        child: Material(
                          color: cs.primary,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: add,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(buttonIcon, size: 18, color: cs.onPrimary),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // List mode (narrow screens)
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Card(
        elevation: 1,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: cs.primary.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surfaceContainerLow,
                cs.surface,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        cs.primary.withValues(alpha: 0.22),
                        cs.primary.withValues(alpha: 0.08),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    getMenuItemIcon(widget.item.name, widget.item.category),
                    size: 22,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.item.name,
                          style: GoogleFonts.outfit(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            '$currencySymbol${widget.item.price.toStringAsFixed(2)}',
                            style: GoogleFonts.outfit(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: cs.primary),
                          ),
                          if (isOutOfStock || isLowStock) ...[
                            const SizedBox(width: 8),
                            _buildStockBadge(
                                isTracked, isOutOfStock, isLowStock, currentStock),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: buttonGradient,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: cs.primary.withValues(alpha: 0.25),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    onPressed: () => _handleAdd(
                      isTracked: isTracked,
                      isOutOfStock: isOutOfStock,
                      currentStock: currentStock,
                    ),
                    icon: Icon(buttonIcon, size: 18),
                    color: buttonFg,
                    tooltip: buttonText,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
