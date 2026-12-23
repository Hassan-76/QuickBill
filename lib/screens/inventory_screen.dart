import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/inventory_item.dart';
import '../models/stock_transaction.dart';
import '../providers/inventory_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/menu_icons.dart';
import '../utils/number_input.dart';
import '../utils/restaurant_theme.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'all'; // 'all', 'low', 'out', 'untracked'
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InventoryItem> _filterItems(List<InventoryItem> allItems) {
    return allItems.where((item) {
      // Search query filter
      final matchesQuery = _searchQuery.isEmpty ||
          item.itemName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.category.toLowerCase().contains(_searchQuery.toLowerCase());
      if (!matchesQuery) return false;

      // Status filter
      switch (_selectedFilter) {
        case 'low':
          return item.isLowStock && !item.isOutOfStock;
        case 'out':
          return item.isOutOfStock;
        case 'untracked':
          return !item.trackStock;
        case 'all':
        default:
          return true;
      }
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Dialog: Enable Tracking (with Starting Stock to prevent auto "Out of Stock")
  // ---------------------------------------------------------------------------
  Future<void> _showEnableTrackingDialog(
      BuildContext context, InventoryItem item) async {
    final qtyController = TextEditingController(text: '10');
    final formKey = GlobalKey<FormState>();
    final cs = Theme.of(context).colorScheme;
    final globalThreshold = context.read<InventoryProvider>().globalThreshold;

    final result = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final enteredQty = int.tryParse(qtyController.text.trim()) ?? 0;

          String previewText;
          Color previewColor;
          IconData previewIcon;

          if (enteredQty <= 0) {
            previewText = 'Out of Stock (0 units)';
            previewColor = Colors.red.shade800;
            previewIcon = Icons.error_outline;
          } else if (enteredQty <= globalThreshold) {
            previewText =
                'Low Stock ($enteredQty left ≤ threshold $globalThreshold)';
            previewColor = Colors.amber.shade900;
            previewIcon = Icons.warning_amber_rounded;
          } else {
            previewText = 'In Stock ($enteredQty units healthy)';
            previewColor = Colors.green.shade800;
            previewIcon = Icons.check_circle_outline;
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.track_changes_outlined, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Enable Stock Tracking',
                          style: GoogleFonts.outfit(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      Text(item.itemName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: cs.primary.withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline,
                                size: 20, color: cs.primary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Enter how many units you have ready right now. This prevents marking it as "Out of Stock"!',
                                style: GoogleFonts.inter(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: qtyController,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [NumberInputFormatter.count()],
                        decoration: const InputDecoration(
                          labelText: 'Initial In-Stock Quantity',
                          hintText: 'e.g. 10',
                          prefixIcon: Icon(Icons.inventory_2_outlined),
                          helperText: 'Current units in stock',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Please enter current quantity';
                          }
                          final n = int.tryParse(val.trim());
                          if (n == null || n < 0) {
                            return 'Enter 0 or a positive whole number';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [5, 10, 20, 50].map((quickQty) {
                          return ActionChip(
                            label: Text('$quickQty units',
                                style: GoogleFonts.inter(fontSize: 12)),
                            onPressed: () {
                              setDialogState(() {
                                qtyController.text = quickQty.toString();
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      // Universal Threshold Info Box
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest
                              .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.tune,
                                size: 16, color: cs.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Universal Alert Threshold: ≤ $globalThreshold units',
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                    fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Live Status Preview
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: previewColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: previewColor.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(previewIcon, size: 16, color: previewColor),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Initial Status: $previewText',
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: previewColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    final qty =
                        int.tryParse(qtyController.text.trim()) ?? 0;
                    Navigator.of(dialogCtx).pop(qty);
                  }
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Enable Tracking'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null && context.mounted) {
      final stock = result;
      final provider = context.read<InventoryProvider>();

      // A count of 0 also has to replace whatever was counted before.
      if (stock > 0 || item.currentStock != 0) {
        await provider.adjustStock(item.menuItemId, stock,
            note: 'Initial inventory on tracking enable');
      }
      await provider.setTracking(item.menuItemId, true);

      if (context.mounted) {
        final statusLabel = stock <= 0
            ? 'Out of Stock (0)'
            : (stock <= globalThreshold
                ? 'Low Stock ($stock left)'
                : '$stock in stock');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Tracking enabled for ${item.itemName} • Status: $statusLabel'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialog: Restock
  // ---------------------------------------------------------------------------
  Future<void> _showRestockDialog(
      BuildContext context, InventoryItem item) async {
    final qtyController = TextEditingController();
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final cs = Theme.of(context).colorScheme;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.add_business_outlined, color: cs.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Restock Item',
                      style: GoogleFonts.outfit(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(item.itemName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 12, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Current Stock:',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: cs.onSurfaceVariant)),
                      Text('${item.currentStock} units',
                          style: GoogleFonts.inter(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: qtyController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [NumberInputFormatter.count()],
                  decoration: const InputDecoration(
                    labelText: 'Units to Add',
                    hintText: 'e.g. 10',
                    prefixIcon: Icon(Icons.add_box_outlined),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter a quantity';
                    }
                    final q = int.tryParse(val.trim());
                    if (q == null || q <= 0) {
                      return 'Enter a positive whole number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                // Quick addition chips
                Wrap(
                  spacing: 8,
                  children: [5, 10, 20, 50].map((addVal) {
                    return ActionChip(
                      label: Text('+$addVal',
                          style: GoogleFonts.inter(fontSize: 12)),
                      onPressed: () {
                        qtyController.text = addVal.toString();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Optional Note / Supplier Batch',
                    hintText: 'e.g. New shipment batch #102',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogCtx).pop(true);
              }
            },
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Confirm Restock'),
          ),
        ],
      ),
    );

    if (result == true && context.mounted) {
      final qty = int.tryParse(qtyController.text.trim()) ?? 0;
      final note = noteController.text.trim();
      await context
          .read<InventoryProvider>()
          .restockItem(item.menuItemId, qty, note: note);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Added $qty units to ${item.itemName} (New stock: ${item.currentStock + qty})'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialog: Adjust Stock (with Quick Helper Chips to set Low Stock, Out of Stock, etc.)
  // ---------------------------------------------------------------------------
  Future<void> _showAdjustDialog(
      BuildContext context, InventoryItem item) async {
    final qtyController =
        TextEditingController(text: item.currentStock.toString());
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final cs = Theme.of(context).colorScheme;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final parsedStock = int.tryParse(qtyController.text.trim()) ?? 0;
          final threshold = item.lowStockThreshold;

          String statusPreview;
          Color statusColor;
          if (parsedStock <= 0) {
            statusPreview = 'Resulting Status: 🔴 Out of Stock (0 units)';
            statusColor = Colors.red.shade800;
          } else if (parsedStock <= threshold) {
            statusPreview =
                'Resulting Status: 🟡 Low Stock ($parsedStock units ≤ threshold $threshold)';
            statusColor = Colors.amber.shade900;
          } else {
            statusPreview =
                'Resulting Status: 🟢 In Stock ($parsedStock units > threshold $threshold)';
            statusColor = Colors.green.shade800;
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.tune, color: Colors.orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Adjust Stock Level',
                          style: GoogleFonts.outfit(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      Text(item.itemName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.errorContainer.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: cs.error.withValues(alpha: 0.3), width: 1),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 20, color: cs.error),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Directly sets stock quantity and logs an audit transaction.',
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: cs.onSurface),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: qtyController,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [NumberInputFormatter.count()],
                        decoration: InputDecoration(
                          labelText: 'New Absolute Stock',
                          hintText: '0',
                          prefixIcon: const Icon(Icons.inventory_outlined),
                          helperText: 'Previous: ${item.currentStock} units',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Please enter new stock value';
                          }
                          final q = int.tryParse(val.trim());
                          if (q == null || q < 0) {
                            return 'Enter 0 or a positive whole number';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      Text('Quick Presets:',
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.warning_amber_rounded,
                                size: 14, color: Colors.orange),
                            label: Text(
                                'Mark as Low Stock (${item.lowStockThreshold})',
                                style: GoogleFonts.inter(fontSize: 11)),
                            onPressed: () {
                              setDialogState(() {
                                qtyController.text =
                                    item.lowStockThreshold.toString();
                                if (noteController.text.isEmpty) {
                                  noteController.text = 'Set to low stock level';
                                }
                              });
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.check_circle_outline,
                                size: 14, color: Colors.green),
                            label: Text(
                                'In Stock (${item.lowStockThreshold + 10})',
                                style: GoogleFonts.inter(fontSize: 11)),
                            onPressed: () {
                              setDialogState(() {
                                qtyController.text =
                                    (item.lowStockThreshold + 10).toString();
                                if (noteController.text.isEmpty) {
                                  noteController.text = 'Inventory count verified';
                                }
                              });
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.remove_circle_outline,
                                size: 14, color: Colors.red),
                            label: Text('Out of Stock (0)',
                                style: GoogleFonts.inter(fontSize: 11)),
                            onPressed: () {
                              setDialogState(() {
                                qtyController.text = '0';
                                if (noteController.text.isEmpty) {
                                  noteController.text = 'Out of stock';
                                }
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // Live Status Preview
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: statusColor.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          statusPreview,
                          style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: statusColor),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: noteController,
                        decoration: const InputDecoration(
                          labelText: 'Reason for Adjustment',
                          hintText:
                              'e.g. Audit correction, spoiled, low stock test',
                          prefixIcon: Icon(Icons.edit_note),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Please provide a reason for the audit trail';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange.shade800,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.of(dialogCtx).pop(true);
                  }
                },
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Adjust Stock'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true && context.mounted) {
      final newStock = int.tryParse(qtyController.text.trim()) ?? 0;
      final note = noteController.text.trim();
      await context
          .read<InventoryProvider>()
          .adjustStock(item.menuItemId, newStock, note: note);

      if (context.mounted) {
        final statusDesc = newStock <= 0
            ? 'Out of Stock'
            : (newStock <= item.lowStockThreshold
                ? 'Low Stock ($newStock left)'
                : '$newStock in stock');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${item.itemName} stock adjusted to $newStock units ($statusDesc)'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialog: Edit Global Low Stock Alert Threshold for All Items
  // ---------------------------------------------------------------------------
  Future<void> _showGlobalThresholdDialog(
      BuildContext context, InventoryProvider provider) async {
    final controller =
        TextEditingController(text: provider.globalThreshold.toString());
    final formKey = GlobalKey<FormState>();
    final cs = Theme.of(context).colorScheme;

    final result = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentVal =
              int.tryParse(controller.text.trim()) ?? provider.globalThreshold;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.warning_amber_rounded, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Universal Low Stock Alert',
                          style: GoogleFonts.outfit(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      Text('Same threshold applied to all items',
                          style: GoogleFonts.inter(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'When any item’s stock count drops to or below this threshold (≤), it will automatically be flagged with a Low Stock alert across the app.',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [NumberInputFormatter.count()],
                      decoration: const InputDecoration(
                        labelText: 'Low Stock Alert Threshold (≤ units)',
                        hintText: '5',
                        prefixIcon: Icon(Icons.tune),
                        suffixText: 'units',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                      validator: (val) {
                        final n = int.tryParse(val?.trim() ?? '');
                        if (n == null || n < 1) {
                          return 'Enter a positive integer (e.g. 5)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    Text('Quick Presets:',
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [2, 3, 5, 8, 10, 15].map((preset) {
                        final isSelected = currentVal == preset;
                        return ChoiceChip(
                          label: Text('≤ $preset units',
                              style: GoogleFonts.inter(fontSize: 12)),
                          selected: isSelected,
                          onSelected: (_) {
                            setDialogState(() {
                              controller.text = preset.toString();
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    final t = int.tryParse(controller.text.trim()) ?? 5;
                    Navigator.of(dialogCtx).pop(t);
                  }
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Save & Apply to All'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null && context.mounted) {
      await provider.setGlobalThreshold(result);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Universal low stock alert threshold updated to ≤ $result units for all items'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialog / Sheet: Transaction History
  // ---------------------------------------------------------------------------
  Future<void> _showHistoryDialog(
      BuildContext context, InventoryItem item) async {
    final cs = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width >= 900;

    final historyFuture =
        context.read<InventoryProvider>().getHistory(item.menuItemId);

    Widget content = FutureBuilder<List<StockTransaction>>(
      future: historyFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          );
        }

        final transactions = snapshot.data ?? [];
        if (transactions.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_toggle_off_outlined,
                      size: 48,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text('No stock movements yet',
                      style: GoogleFonts.outfit(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('Restocks, sales, and adjustments will appear here.',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: cs.onSurfaceVariant),
                      textAlign: TextAlign.center),
                ],
              ),
            ),
          );
        }

        final dateFormat = DateFormat('MMM dd, yyyy • h:mm a');

        return ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: transactions.length,
          separatorBuilder: (context, index) =>
              Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
          itemBuilder: (context, index) {
            final tx = transactions[index];
            final isPositive = tx.quantity > 0;

            Color typeColor;
            IconData typeIcon;
            String typeLabel;

            switch (tx.type) {
              case 'restock':
                typeColor = Colors.green.shade700;
                typeIcon = Icons.add_circle_outline;
                typeLabel = 'Restock';
                break;
              case 'sale':
                typeColor = Colors.blue.shade700;
                typeIcon = Icons.point_of_sale_outlined;
                typeLabel = 'Sale';
                break;
              case 'adjustment':
                typeColor = Colors.orange.shade800;
                typeIcon = Icons.tune;
                typeLabel = 'Adjustment';
                break;
              case 'return':
                typeColor = Colors.purple.shade700;
                typeIcon = Icons.replay;
                typeLabel = 'Return';
                break;
              default:
                typeColor = cs.primary;
                typeIcon = Icons.sync_alt;
                typeLabel = tx.type;
            }

            return ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(typeIcon, color: typeColor, size: 20),
              ),
              title: Row(
                children: [
                  Text(typeLabel,
                      style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: typeColor)),
                  const Spacer(),
                  Text(
                    '${isPositive ? '+' : ''}${tx.quantity}',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: isPositive
                          ? Colors.green.shade700
                          : (tx.quantity < 0
                              ? Colors.red.shade700
                              : cs.onSurface),
                    ),
                  ),
                ],
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        'Stock: ${tx.previousStock} → ${tx.newStock}',
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(width: 8),
                      Text('•',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          dateFormat.format(tx.createdAt),
                          style: GoogleFonts.inter(
                              fontSize: 11, color: cs.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (tx.note.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      tx.note,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.8)),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );

    if (isWide) {
      await showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.history, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Stock Movement Audit',
                        style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
                    Text(item.itemName,
                        style: GoogleFonts.inter(
                            fontSize: 13, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            height: 420,
            child: content,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } else {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (sheetCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.history, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Stock Movement Audit',
                                style: GoogleFonts.outfit(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700)),
                            Text(item.itemName,
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.55,
                  child: content,
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Bottom Sheet for Mobile Details
  // ---------------------------------------------------------------------------
  void _showItemActionSheet(BuildContext context, InventoryItem item) {
    final cs = Theme.of(context).colorScheme;
    final currency = context.read<SettingsProvider>().currencySymbol;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      getMenuItemIcon(item.itemName, item.category),
                      color: cs.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.itemName,
                            style: GoogleFonts.outfit(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                            '${item.category} • $currency${item.price.toStringAsFixed(2)}',
                            style: GoogleFonts.inter(
                                fontSize: 13, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  _buildStockBadge(item),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // Tracking Toggle Tile
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Track Stock for this Item',
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  item.trackStock
                      ? 'Stock is tracked and deducted on sales'
                      : 'Untracked (unlimited stock)',
                  style: GoogleFonts.inter(
                      fontSize: 12, color: cs.onSurfaceVariant),
                ),
                value: item.trackStock,
                onChanged: (val) {
                  Navigator.of(sheetCtx).pop();
                  if (val && item.currentStock == 0) {
                    _showEnableTrackingDialog(context, item);
                  } else {
                    context
                        .read<InventoryProvider>()
                        .setTracking(item.menuItemId, val);
                  }
                },
              ),
              const SizedBox(height: 8),

              // Action Buttons Row
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _showRestockDialog(context, item);
                      },
                      icon: const Icon(Icons.add_business_outlined, size: 18),
                      label: const Text('Restock'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _showAdjustDialog(context, item);
                      },
                      icon: const Icon(Icons.tune, size: 18),
                      label: const Text('Adjust'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _showHistoryDialog(context, item);
                      },
                      icon: const Icon(Icons.history, size: 18),
                      label: const Text('Transaction History'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stock Status Badge Widget
  // ---------------------------------------------------------------------------
  Widget _buildStockBadge(InventoryItem item) {
    if (!item.trackStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: Colors.grey.withValues(alpha: 0.25), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.do_not_disturb_on_outlined,
                size: 13, color: Colors.grey),
            const SizedBox(width: 5),
            Text('Untracked',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade400)),
          ],
        ),
      );
    }

    if (item.isOutOfStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          gradient: RestaurantTheme.outOfStockGradient,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: const Color(0xFFEF5350).withValues(alpha: 0.5), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 13, color: Color(0xFFFF8A80)),
            const SizedBox(width: 5),
            Text('Out of Stock (0)',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFFF8A80))),
          ],
        ),
      );
    }

    if (item.isLowStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          gradient: RestaurantTheme.lowStockGradient,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: const Color(0xFFFFB74D).withValues(alpha: 0.5), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber_rounded,
                size: 13, color: Color(0xFFFFD180)),
            const SizedBox(width: 5),
            Text('Low: ${item.currentStock} left',
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFFFD180))),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: RestaurantTheme.inStockGradient,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: const Color(0xFF66BB6A).withValues(alpha: 0.4), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_outline,
              size: 13, color: Color(0xFFA5D6A7)),
          const SizedBox(width: 5),
          Text('${item.currentStock} in stock',
              style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFA5D6A7))),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build Method
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width >= 900;
    final currency = context.watch<SettingsProvider>().currencySymbol;

    return Consumer<InventoryProvider>(
      builder: (context, invProvider, child) {
        final allItems = invProvider.items;
        final filteredItems = _filterItems(allItems);

        final totalProducts = invProvider.totalProductsCount;
        final trackedCount = invProvider.trackedCount;
        final lowStockCount = invProvider.lowStockCount;
        final outOfStockCount = invProvider.outOfStockCount;

        return RefreshIndicator(
          onRefresh: () => invProvider.loadInventory(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(isWide ? 28 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Metric Summary Cards
                _buildSummarySection(
                  isWide,
                  cs,
                  totalProducts: totalProducts,
                  trackedCount: trackedCount,
                  lowStockCount: lowStockCount,
                  outOfStockCount: outOfStockCount,
                ),
                const SizedBox(height: 18),

                // 2. Universal Low Stock Alert Card
                _buildGlobalThresholdCard(cs, invProvider, isWide),
                const SizedBox(height: 18),

                // 3. Search & Filter Bar
                _buildSearchAndFilterBar(isWide, cs, filteredItems.length),
                const SizedBox(height: 18),

                // 4. Products List / Table
                if (filteredItems.isEmpty)
                  _buildEmptyState(cs)
                else if (isWide)
                  _buildDesktopTable(filteredItems, cs, currency)
                else
                  _buildMobileList(filteredItems, cs, currency),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Universal Low Stock Alert Threshold Card
  // ---------------------------------------------------------------------------
  Widget _buildGlobalThresholdCard(
      ColorScheme cs, InventoryProvider invProvider, bool isWide) {
    return Container(
      decoration: BoxDecoration(
        gradient: RestaurantTheme.darkCardGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: RestaurantTheme.brand.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: isWide
            ? Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: RestaurantTheme.brandGradient,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: RestaurantTheme.brand.withValues(alpha: 0.3),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.tune, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Low Stock Alert Threshold',
                              style: GoogleFonts.outfit(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: RestaurantTheme.saffron),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: RestaurantTheme.brand.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: RestaurantTheme.brand.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                'Store-Wide',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: RestaurantTheme.brandLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Items with stock at or below this count (≤ threshold) trigger Low Stock warnings across the catalog.',
                          style: GoogleFonts.inter(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: RestaurantTheme.brand.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: RestaurantTheme.brand.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 18, color: RestaurantTheme.brandLight),
                        const SizedBox(width: 8),
                        Text(
                          '≤ ${invProvider.globalThreshold} units',
                          style: GoogleFonts.outfit(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: RestaurantTheme.saffron,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    decoration: BoxDecoration(
                      gradient: RestaurantTheme.buttonGradient,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: RestaurantTheme.brand.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          _showGlobalThresholdDialog(context, invProvider),
                      icon: const Icon(Icons.edit, size: 16),
                      label: const Text('Change Threshold'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: RestaurantTheme.brandGradient,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.tune, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Low Stock Alert Threshold',
                              style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: RestaurantTheme.saffron),
                            ),
                            Text(
                              'Universal limit for all items',
                              style: GoogleFonts.inter(
                                  fontSize: 11, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: RestaurantTheme.brand.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: RestaurantTheme.brand.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.warning_amber_rounded,
                                  size: 16, color: RestaurantTheme.brandLight),
                              const SizedBox(width: 6),
                              Text(
                                '≤ ${invProvider.globalThreshold} units',
                                style: GoogleFonts.outfit(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: RestaurantTheme.saffron,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        decoration: BoxDecoration(
                          gradient: RestaurantTheme.buttonGradient,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _showGlobalThresholdDialog(context, invProvider),
                          icon: const Icon(Icons.edit, size: 15),
                          label: const Text('Change'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            shadowColor: Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Metric Summary Cards Row / Grid (Interactive filtering)
  // ---------------------------------------------------------------------------
  Widget _buildSummarySection(
    bool isWide,
    ColorScheme cs, {
    required int totalProducts,
    required int trackedCount,
    required int lowStockCount,
    required int outOfStockCount,
  }) {
    final cards = [
      _buildMetricCard(
        title: 'Total Items',
        count: totalProducts,
        icon: Icons.inventory_2_outlined,
        color: cs.primary,
        bgColor: cs.primaryContainer.withValues(alpha: 0.4),
        onTap: () => setState(() => _selectedFilter = 'all'),
      ),
      _buildMetricCard(
        title: 'Tracked Items',
        count: trackedCount,
        icon: Icons.track_changes_outlined,
        color: Colors.teal.shade700,
        bgColor: Colors.teal.withValues(alpha: 0.12),
        onTap: () => setState(() => _selectedFilter = 'all'),
      ),
      _buildMetricCard(
        title: 'Low Stock Alerts',
        count: lowStockCount,
        icon: Icons.warning_amber_rounded,
        color: Colors.amber.shade900,
        bgColor: Colors.amber.withValues(alpha: 0.15),
        isAlert: lowStockCount > 0,
        onTap: () => setState(() => _selectedFilter = 'low'),
      ),
      _buildMetricCard(
        title: 'Out of Stock',
        count: outOfStockCount,
        icon: Icons.remove_shopping_cart_outlined,
        color: Colors.red.shade700,
        bgColor: Colors.red.withValues(alpha: 0.12),
        isAlert: outOfStockCount > 0,
        onTap: () => setState(() => _selectedFilter = 'out'),
      ),
    ];

    if (isWide) {
      return Row(
        children: cards
            .map((card) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: card,
                  ),
                ))
            .toList(),
      );
    }

    // 2x2 grid on mobile
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required Color bgColor,
    bool isAlert = false,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: RestaurantTheme.darkCardGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAlert
              ? color.withValues(alpha: 0.5)
              : RestaurantTheme.darkBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.25)),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text(
                        '$count',
                        style: GoogleFonts.outfit(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: isAlert ? color : RestaurantTheme.saffron,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Search & Filter Controls
  // ---------------------------------------------------------------------------
  Widget _buildSearchAndFilterBar(
      bool isWide, ColorScheme cs, int resultCount) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: isWide
            ? Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search items by name or category...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  ),
                  const SizedBox(width: 16),
                  _buildSegmentedFilter(),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search items...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _buildFilterChips(),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildSegmentedFilter() {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(
            value: 'all',
            label: Text('All'),
            icon: Icon(Icons.view_list_outlined)),
        ButtonSegment(
            value: 'low',
            label: Text('Low Stock'),
            icon: Icon(Icons.warning_amber_rounded)),
        ButtonSegment(
            value: 'out',
            label: Text('Out of Stock'),
            icon: Icon(Icons.remove_shopping_cart_outlined)),
        ButtonSegment(
            value: 'untracked',
            label: Text('Untracked'),
            icon: Icon(Icons.do_not_disturb_on_outlined)),
      ],
      selected: {_selectedFilter},
      onSelectionChanged: (val) => setState(() => _selectedFilter = val.first),
    );
  }

  Widget _buildFilterChips() {
    final filters = [
      {'key': 'all', 'label': 'All Items'},
      {'key': 'low', 'label': 'Low Stock'},
      {'key': 'out', 'label': 'Out of Stock'},
      {'key': 'untracked', 'label': 'Untracked'},
    ];
    return Row(
      children: filters.map((f) {
        final selected = _selectedFilter == f['key'];
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            label: Text(f['label']!),
            selected: selected,
            onSelected: (_) => setState(() => _selectedFilter = f['key']!),
          ),
        );
      }).toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // Empty State
  // ---------------------------------------------------------------------------
  Widget _buildEmptyState(ColorScheme cs) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inventory_2_outlined,
                  size: 48,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
              const SizedBox(height: 16),
              Text('No matching inventory items',
                  style: GoogleFonts.outfit(
                      fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(
                _searchQuery.isNotEmpty
                    ? 'No products matched "$_searchQuery"'
                    : 'No items currently match the selected status filter.',
                style: GoogleFonts.inter(
                    fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              if (_selectedFilter != 'all' || _searchQuery.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                      _selectedFilter = 'all';
                    });
                  },
                  icon: const Icon(Icons.filter_alt_off),
                  label: const Text('Reset Filters'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Desktop Table View (Aligned Headers and Controls)
  // ---------------------------------------------------------------------------
  Widget _buildDesktopTable(
      List<InventoryItem> items, ColorScheme cs, String currency) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
              border: Border(
                  bottom: BorderSide(color: cs.outlineVariant, width: 1)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text('ITEM',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('CATEGORY',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('PRICE',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('CURRENT STOCK',
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
                ),
                // Aligned Tracking Switch Column
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Text('TRACKING',
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurfaceVariant)),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text('ACTIONS',
                      textAlign: TextAlign.end,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant)),
                ),
              ],
            ),
          ),
          // Table Rows
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (context, index) =>
                Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
            itemBuilder: (context, index) {
              final item = items[index];
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  children: [
                    // Item Name & Icon
                    Expanded(
                      flex: 4,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              getMenuItemIcon(item.itemName, item.category),
                              color: cs.primary,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.itemName,
                              style: GoogleFonts.inter(
                                  fontSize: 14, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Category
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.category,
                        style: GoogleFonts.inter(
                            fontSize: 13, color: cs.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),

                    // Price
                    Expanded(
                      flex: 2,
                      child: Text(
                        '$currency${item.price.toStringAsFixed(2)}',
                        style: GoogleFonts.inter(
                            fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),

                    // Stock badge
                    Expanded(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _buildStockBadge(item),
                      ),
                    ),

                    // Tracking Toggle (Centered, perfectly under TRACKING header)
                    Expanded(
                      flex: 2,
                      child: Center(
                        child: Switch(
                          value: item.trackStock,
                          onChanged: (val) {
                            if (val && item.currentStock == 0) {
                              // Avoid automatically marking as Out of Stock!
                              // Prompt user to enter their current on-hand stock
                              _showEnableTrackingDialog(context, item);
                            } else {
                              context
                                  .read<InventoryProvider>()
                                  .setTracking(item.menuItemId, val);
                            }
                          },
                        ),
                      ),
                    ),

                    // Actions
                    Expanded(
                      flex: 3,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _showRestockDialog(context, item),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Restock'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 0),
                              textStyle: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton.icon(
                            onPressed: () => _showAdjustDialog(context, item),
                            icon: const Icon(Icons.tune, size: 15),
                            label: const Text('Adjust'),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 0),
                              textStyle: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Audit History',
                            icon: const Icon(Icons.history, size: 18),
                            onPressed: () => _showHistoryDialog(context, item),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Mobile Card List View
  // ---------------------------------------------------------------------------
  Widget _buildMobileList(
      List<InventoryItem> items, ColorScheme cs, String currency) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          elevation: 1,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _showItemActionSheet(context, item),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          getMenuItemIcon(item.itemName, item.category),
                          color: cs.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.itemName,
                              style: GoogleFonts.outfit(
                                  fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.category} • $currency${item.price.toStringAsFixed(2)}',
                              style: GoogleFonts.inter(
                                  fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      _buildStockBadge(item),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            item.trackStock
                                ? Icons.check_circle_outline
                                : Icons.remove_circle_outline,
                            size: 14,
                            color: item.trackStock
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            item.trackStock ? 'Tracking ON' : 'Untracked',
                            style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: item.trackStock
                                    ? cs.primary
                                    : cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _showRestockDialog(context, item),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Restock'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 0),
                              textStyle: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            icon: const Icon(Icons.more_horiz, size: 18),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                _showItemActionSheet(context, item),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
