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

    if (!isTracked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.item.name} is untracked in inventory and cannot be added',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.orange.shade800,
        ),
      );
      return;
    }

    if (isOutOfStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.block, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.item.name} is out of stock',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade800,
        ),
      );
      return;
    }

    final added = context.read<CartProvider>().addItem(
          widget.item,
          maxAvailableStock: currentStock,
          isTracked: isTracked,
        );

    if (!added) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Maximum available stock ($currentStock) already in cart',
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

    final cart = context.watch<CartProvider>();
    final cartIndex =
        cart.items.indexWhere((it) => it.menuItem.id == widget.item.id);
    final inCartQty = cartIndex >= 0 ? cart.items[cartIndex].quantity : 0;
    final isMaxInCart = isTracked && !isOutOfStock && inCartQty >= currentStock;
    final isAddDisabled = !isTracked || isOutOfStock || isMaxInCart;

    String buttonText;
    IconData buttonIcon;
    Color buttonBg;
    Color buttonFg;
    Gradient? buttonGradient;

    if (!isTracked) {
      buttonText = 'Untracked';
      buttonIcon = Icons.not_interested;
      buttonBg = Colors.grey.withValues(alpha: 0.15);
      buttonFg = Colors.grey.shade400;
      buttonGradient = null;
    } else if (isOutOfStock) {
      buttonText = 'Out of Stock';
      buttonIcon = Icons.block;
      buttonBg = Colors.red.withValues(alpha: 0.18);
      buttonFg = const Color(0xFFFFA4A9);
      buttonGradient = null;
    } else if (isMaxInCart) {
      buttonText = 'Max in Cart ($currentStock)';
      buttonIcon = Icons.check_circle_outline;
      buttonBg = Colors.amber.withValues(alpha: 0.18);
      buttonFg = const Color(0xFFFFCC80);
      buttonGradient = null;
    } else {
      buttonText = 'Add to Order';
      buttonIcon = Icons.add;
      buttonBg = Colors.transparent;
      buttonFg = Colors.white;
      buttonGradient = RestaurantTheme.buttonGradient;
    }

    if (widget.gridMode) {
      return ScaleTransition(
        scale: _scaleAnimation,
        child: Card(
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: 0.25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: cs.primary.withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  cs.surfaceContainerLow,
                  cs.surface,
                ],
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _handleAdd(
                isTracked: isTracked,
                isOutOfStock: isOutOfStock,
                currentStock: currentStock,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            cs.primary.withValues(alpha: 0.22),
                            cs.primary.withValues(alpha: 0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Icon(
                        getMenuItemIcon(
                            widget.item.name, widget.item.category),
                        size: 28,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.item.name,
                      style: GoogleFonts.outfit(
                          fontSize: 14, fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$currencySymbol${widget.item.price.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                        if (!isTracked || isOutOfStock || isLowStock) ...[
                          const SizedBox(width: 6),
                          _buildStockBadge(
                              isTracked, isOutOfStock, isLowStock, currentStock),
                        ],
                      ],
                    ),
                    const Spacer(),
                    Container(
                      width: double.infinity,
                      decoration: buttonGradient != null
                          ? BoxDecoration(
                              gradient: buttonGradient,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: cs.primary.withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            )
                          : null,
                      child: ElevatedButton.icon(
                        onPressed: () => _handleAdd(
                          isTracked: isTracked,
                          isOutOfStock: isOutOfStock,
                          currentStock: currentStock,
                        ),
                        icon: Icon(buttonIcon, size: 16),
                        label: Text(
                          buttonText,
                          style: GoogleFonts.inter(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: buttonBg,
                          foregroundColor: buttonFg,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: isAddDisabled
                                ? BorderSide(
                                    color: buttonFg.withValues(alpha: 0.35),
                                    width: 0.8)
                                : BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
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
                          if (!isTracked || isOutOfStock || isLowStock) ...[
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
                  decoration: buttonGradient != null
                      ? BoxDecoration(
                          gradient: buttonGradient,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: cs.primary.withValues(alpha: 0.25),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        )
                      : BoxDecoration(
                          color: buttonBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: buttonFg.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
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
