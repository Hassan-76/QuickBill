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
      final hue = categoryColor(widget.item.category);
      final icon = getMenuItemIcon(widget.item.name, widget.item.category);
      final radius = BorderRadius.circular(18);
      const onHue = Color(0xFF1A1208);
      final price = widget.item.price == widget.item.price.roundToDouble()
          ? widget.item.price.toStringAsFixed(0)
          : widget.item.price.toStringAsFixed(2);
      return ScaleTransition(
        scale: _scaleAnimation,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              if (inOrder > 0)
                BoxShadow(
                  color: hue.withValues(alpha: 0.35),
                  blurRadius: 18,
                  spreadRadius: -2,
                ),
            ],
          ),
          child: Material(
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: inOrder > 0 ? hue : cs.outlineVariant,
                width: inOrder > 0 ? 1.6 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: add,
              hoverColor: hue.withValues(alpha: 0.06),
              splashColor: hue.withValues(alpha: 0.18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Tinted "art" band: category colour, big faint icon.
                  SizedBox(
                    height: 84,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  hue.withValues(alpha: 0.30),
                                  hue.withValues(alpha: 0.05),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: -14,
                          bottom: -22,
                          child: Icon(icon,
                              size: 96, color: hue.withValues(alpha: 0.14)),
                        ),
                        Positioned(
                          left: 14,
                          top: 14,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: hue,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: hue.withValues(alpha: 0.45),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Icon(icon, size: 24, color: onHue),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          top: 10,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            transitionBuilder: (c, a) =>
                                ScaleTransition(scale: a, child: c),
                            child: inOrder > 0
                                ? Container(
                                    key: Key('inOrder_${widget.item.id}_$inOrder'),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: cs.surface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: hue),
                                    ),
                                    child: Text('×$inOrder',
                                        style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: hue)),
                                  )
                                : (isOutOfStock || isLowStock)
                                    ? _buildStockBadge(isTracked, isOutOfStock,
                                        isLowStock, currentStock)
                                    : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              widget.item.name,
                              style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text.rich(
                                    TextSpan(children: [
                                      TextSpan(
                                          text: currencySymbol,
                                          style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: cs.onSurfaceVariant)),
                                      TextSpan(
                                          text: price,
                                          style: GoogleFonts.outfit(
                                              fontSize: 19,
                                              fontWeight: FontWeight.w800,
                                              color: cs.onSurface)),
                                    ]),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: buttonText,
                                child: Material(
                                  color: hue,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: add,
                                    child: const Padding(
                                      padding: EdgeInsets.all(7),
                                      child: Icon(buttonIcon,
                                          size: 18, color: onHue),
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
