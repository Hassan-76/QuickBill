import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../utils/number_input.dart';
import '../models/menu_item.dart';
import '../providers/inventory_provider.dart';
import '../providers/menu_provider.dart';
import '../providers/settings_provider.dart';
import '../services/pin_service.dart';
import '../widgets/pin_dialog.dart';
import '../utils/menu_icons.dart';

class ManageMenuScreen extends StatefulWidget {
  const ManageMenuScreen({super.key});

  @override
  State<ManageMenuScreen> createState() => _ManageMenuScreenState();
}

class _ManageMenuScreenState extends State<ManageMenuScreen> {
  final PinService _pinService = PinService();
  bool _hasPin = false;
  String _selectedCategory = '';
  final ValueNotifier<Map<String, double>> _pendingChanges = ValueNotifier({});

  @override
  void dispose() {
    _pendingChanges.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _checkPinStatus();
    // Initialize category on next tick when provider is available
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final menu = context.read<MenuProvider>();
      if (menu.categories.isNotEmpty) {
        setState(() => _selectedCategory = menu.categories.first);
      }
    });
  }

  Future<void> _checkPinStatus() async {
    final hasPin = await _pinService.isPinSet();
    if (mounted) {
      setState(() => _hasPin = hasPin);
    }
  }

  // ---------------------------------------------------------------------------
  // Dialogs: Add/Edit Product
  // ---------------------------------------------------------------------------
  Future<void> _showProductDialog({MenuItem? itemToEdit}) async {
    final menuProvider = context.read<MenuProvider>();
    final settingsProvider = context.read<SettingsProvider>();
    final currency = settingsProvider.currencySymbol;

    final isEditing = itemToEdit != null;
    final nameController =
        TextEditingController(text: itemToEdit?.name ?? '');
    final priceController = TextEditingController(
        text: itemToEdit != null ? itemToEdit.price.toStringAsFixed(2) : '');
    final initialStockController = TextEditingController();
    final newCategoryController = TextEditingController();

    // Available categories
    final availableCategories = List<String>.from(menuProvider.categories);
    if (!availableCategories.contains('General')) {
      availableCategories.add('General');
    }

    String selectedCat = itemToEdit?.category ??
        (_selectedCategory.isNotEmpty ? _selectedCategory : availableCategories.first);
    if (!availableCategories.contains(selectedCat)) {
      availableCategories.add(selectedCat);
    }

    bool isCreatingNewCategory = false;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    isEditing ? Icons.edit_note : Icons.add_circle_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isEditing ? 'Edit Menu Item' : 'Add Menu Item',
                    style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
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
                        // Name
                        TextFormField(
                          controller: nameController,
                          decoration: const InputDecoration(
                            labelText: 'Item Name',
                            hintText: 'e.g. Chicken Biryani (Full)',
                            prefixIcon: Icon(Icons.auto_awesome_outlined),
                          ),
                          autofocus: !isEditing,
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please enter an item name';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Price
                        TextFormField(
                          controller: priceController,
                          inputFormatters: [NumberInputFormatter.money()],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Price',
                            prefixText: '$currency ',
                            hintText: '0.00',
                            prefixIcon: const Icon(Icons.payments_outlined),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please enter a price';
                            }
                            if (parseAmount(val) == null) {
                              return 'Please enter a valid price';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Category selection
                        if (!isCreatingNewCategory) ...[
                          DropdownButtonFormField<String>(
                            initialValue: selectedCat,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              prefixIcon: Icon(Icons.category_outlined),
                            ),
                            items: [
                              ...availableCategories.map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  )),
                              const DropdownMenuItem(
                                value: '__NEW__',
                                child: Text(
                                  '+ Add New Category…',
                                  style: TextStyle(
                                      color: Colors.blueAccent,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val == '__NEW__') {
                                setDialogState(() {
                                  isCreatingNewCategory = true;
                                });
                              } else if (val != null) {
                                setDialogState(() {
                                  selectedCat = val;
                                });
                              }
                            },
                          ),
                        ] else ...[
                          TextFormField(
                            controller: newCategoryController,
                            decoration: InputDecoration(
                              labelText: 'New Category Name',
                              hintText: 'e.g. Special Deals',
                              prefixIcon: const Icon(Icons.create_new_folder_outlined),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: 'Choose existing category',
                                onPressed: () {
                                  setDialogState(() {
                                    isCreatingNewCategory = false;
                                  });
                                },
                              ),
                            ),
                            validator: (val) {
                              if (isCreatingNewCategory &&
                                  (val == null || val.trim().isEmpty)) {
                                return 'Please enter a category name';
                              }
                              return null;
                            },
                          ),
                        ],

                        // Initial stock (only for new products)
                        if (!isEditing) ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: initialStockController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Count as units (Optional)',
                              hintText: 'e.g. 24 cans',
                              prefixIcon: Icon(Icons.inventory_2_outlined),
                              helperText:
                                  'For ready-made items. Cooked dishes: add a recipe in Kitchen',
                            ),
                            validator: (val) {
                              final v = val?.trim() ?? '';
                              if (v.isEmpty) return null;
                              final n = int.tryParse(v);
                              if (n == null || n < 0) {
                                return 'Enter a whole number (0 or more)';
                              }
                              return null;
                            },
                          ),
                        ],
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
                FilledButton(
                  onPressed: () {
                    if (formKey.currentState?.validate() ?? false) {
                      Navigator.of(dialogCtx).pop(true);
                    }
                  },
                  child: Text(isEditing ? 'Save Changes' : 'Add Item'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true) {
      final name = nameController.text.trim();
      final price = parseAmount(priceController.text) ?? 0.0;
      final finalCat = isCreatingNewCategory
          ? newCategoryController.text.trim()
          : selectedCat.trim();

      if (isEditing) {
        await menuProvider.updateItem(
          id: itemToEdit.id,
          name: name,
          price: price,
          category: finalCat,
        );
        if (mounted) {
          context.read<InventoryProvider>().loadInventory();
          setState(() => _selectedCategory = finalCat);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$name updated successfully!'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        final initialStock =
            int.tryParse(initialStockController.text.trim()) ?? 0;
        await menuProvider.addItem(
          name: name,
          price: price,
          category: finalCat,
          initialStock: initialStock,
          trackStock: initialStock > 0,
        );
        if (mounted) {
          context.read<InventoryProvider>().loadInventory();
          setState(() => _selectedCategory = finalCat);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(initialStock > 0
                  ? '$name added with $initialStock in stock.'
                  : '$name added. Add its recipe in Kitchen > Recipes & Costs.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialog: Add Category
  // ---------------------------------------------------------------------------
  Future<void> _showAddCategoryDialog() async {
    final catController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.create_new_folder_outlined,
                color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Text('Add Category',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
          ],
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: catController,
            decoration: const InputDecoration(
              labelText: 'Category Name',
              hintText: 'e.g. Soups, Breakfast',
              prefixIcon: Icon(Icons.category_outlined),
            ),
            autofocus: true,
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Please enter category name';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogCtx).pop(true);
              }
            },
            child: const Text('Add Category'),
          ),
        ],
      ),
    );

    if (created == true && mounted) {
      final cat = catController.text.trim();
      await context.read<MenuProvider>().addCategory(cat);
      setState(() => _selectedCategory = cat);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Category '$cat' created!"),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Delete Product Confirmation
  // ---------------------------------------------------------------------------
  Future<void> _confirmDeleteItem(MenuItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline, color: Colors.red),
            const SizedBox(width: 10),
            Text('Remove Product',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          "Are you sure you want to remove '${item.name}' from the menu? This cannot be undone.",
          style: GoogleFonts.inter(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      // Clear from pending changes if present
      final pending = Map<String, double>.from(_pendingChanges.value);
      pending.remove(item.id);
      _pendingChanges.value = pending;

      await context.read<MenuProvider>().removeItem(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("'${item.name}' removed from menu"),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Delete Category Confirmation
  // ---------------------------------------------------------------------------
  Future<void> _confirmDeleteCategory(String category) async {
    final count = context.read<MenuProvider>().itemsByCategory(category).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.delete_sweep_outlined, color: Colors.red),
            const SizedBox(width: 10),
            Text('Delete Category',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          count > 0
              ? "Delete category '$category' and all its $count product(s)? This cannot be undone."
              : "Delete empty category '$category'?",
          style: GoogleFonts.inter(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Delete Category'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final menuProvider = context.read<MenuProvider>();
      await menuProvider.deleteCategory(category);
      if (!mounted) return;
      final remaining = menuProvider.categories;
      setState(() {
        _selectedCategory = remaining.isNotEmpty ? remaining.first : '';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Category '$category' deleted"),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Reset Defaults Confirmation
  // ---------------------------------------------------------------------------
  Future<void> _confirmResetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.restore, color: Colors.orange),
            const SizedBox(width: 10),
            Text('Reset Menu',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          'Reset the entire menu to default starter items? All custom additions and edits will be replaced.',
          style: GoogleFonts.inter(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Reset to Defaults'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      _pendingChanges.value = {};
      final menuProvider = context.read<MenuProvider>();
      try {
        await menuProvider.resetToDefaults();
      } catch (e) {
        debugPrint('Reset to defaults failed: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
                'The menu was not reset; nothing changed. Please try again.'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      if (!mounted) return;
      final cats = menuProvider.categories;
      setState(() {
        _selectedCategory = cats.isNotEmpty ? cats.first : '';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Menu reset to starter defaults'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: ValueListenableBuilder<Map<String, double>>(
        valueListenable: _pendingChanges,
        builder: (context, changes, child) {
          if (changes.isEmpty) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: () {
              final menu = context.read<MenuProvider>();
              int count = 0;
              changes.forEach((id, price) {
                menu.updatePrice(id, price);
                count++;
              });
              _pendingChanges.value = {};
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Updated $count item(s) successfully!'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.check),
            label: const Text('Confirm Price Changes'),
          );
        },
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Admin Settings
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.admin_panel_settings,
                                  color: cs.primary, size: 20),
                              const SizedBox(width: 10),
                              Text('Admin Settings',
                                  style: GoogleFonts.outfit(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                                _hasPin ? 'Change Admin PIN' : 'Setup Admin PIN',
                                style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                _hasPin
                                    ? 'Update your 4-6 digit security PIN'
                                    : 'Create a PIN to protect sensitive actions',
                                style: GoogleFonts.inter(fontSize: 12)),
                            trailing: FilledButton(
                              onPressed: () async {
                                if (_hasPin) {
                                  final success = await PinDialog.show(context,
                                      title: 'Enter Current PIN');
                                  if (!success) return;
                                }

                                if (!context.mounted) return;
                                final created = await showDialog<bool>(
                                  context: context,
                                  barrierDismissible: false,
                                  builder: (_) => const PinDialog(
                                      title: 'Create Admin PIN',
                                      isSettingNewPin: true),
                                );
                                if (created == true) {
                                  _checkPinStatus();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content:
                                            Text('Admin PIN successfully set!')),
                                  );
                                }
                              },
                              child: Text(_hasPin ? 'Change' : 'Setup'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. General Settings
                  Consumer<SettingsProvider>(
                    builder: (context, settings, child) {
                      return Card(
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.settings,
                                      color: cs.primary, size: 20),
                                  const SizedBox(width: 10),
                                  Text('General Settings',
                                      style: GoogleFonts.outfit(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700)),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 24,
                                runSpacing: 16,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Thermal Paper Width',
                                          style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 8),
                                      SegmentedButton<int>(
                                        segments: const [
                                          ButtonSegment<int>(
                                              value: 80,
                                              label: Text('80 mm'),
                                              icon: Icon(Icons.receipt_long)),
                                          ButtonSegment<int>(
                                              value: 58,
                                              label: Text('58 mm'),
                                              icon: Icon(Icons.receipt)),
                                        ],
                                        selected: {settings.paperWidthMm},
                                        onSelectionChanged: (newSelection) {
                                          settings
                                              .setPaperWidth(newSelection.first);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                                content: Text(
                                                    'Paper width set to ${newSelection.first}mm'),
                                                behavior:
                                                    SnackBarBehavior.floating),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Currency',
                                          style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: cs.surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: cs.outlineVariant
                                                  .withValues(alpha: 0.5)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.payments_outlined,
                                                size: 18, color: cs.primary),
                                            const SizedBox(width: 8),
                                            Text('PKR (Rs.)',
                                                style: GoogleFonts.inter(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: cs.primaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text('Default',
                                                  style: GoogleFonts.inter(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: cs.primary)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Dine-in Tables',
                                          style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton.outlined(
                                            key: const Key('tablesMinus'),
                                            tooltip: 'Fewer tables',
                                            icon: const Icon(Icons.remove),
                                            onPressed: settings.tableCount > 1
                                                ? () => settings.setTableCount(
                                                    settings.tableCount - 1)
                                                : null,
                                          ),
                                          SizedBox(
                                            width: 44,
                                            child: Text(
                                              '${settings.tableCount}',
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.outfit(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                          IconButton.outlined(
                                            key: const Key('tablesPlus'),
                                            tooltip: 'More tables',
                                            icon: const Icon(Icons.add),
                                            onPressed: settings.tableCount <
                                                    SettingsProvider.kMaxTables
                                                ? () => settings.setTableCount(
                                                    settings.tableCount + 1)
                                                : null,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Receipt QR Code',
                                          style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 8),
                                      SegmentedButton<bool>(
                                        segments: const [
                                          ButtonSegment<bool>(
                                              value: true,
                                              label: Text('Show'),
                                              icon: Icon(Icons.qr_code)),
                                          ButtonSegment<bool>(
                                              value: false,
                                              label: Text('Hide'),
                                              icon:
                                                  Icon(Icons.visibility_off)),
                                        ],
                                        selected: {settings.showQrCode},
                                        onSelectionChanged: (newSelection) {
                                          settings.setShowQrCode(
                                              newSelection.first);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                                content: Text(
                                                    'QR Code ${newSelection.first ? 'enabled' : 'disabled'}'),
                                                behavior:
                                                    SnackBarBehavior.floating),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('App Theme',
                                          style: GoogleFonts.inter(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 8),
                                      SegmentedButton<ThemeMode>(
                                        segments: const [
                                          ButtonSegment<ThemeMode>(
                                              value: ThemeMode.light,
                                              label: Text('Light'),
                                              icon: Icon(Icons.light_mode)),
                                          ButtonSegment<ThemeMode>(
                                              value: ThemeMode.dark,
                                              label: Text('Dark'),
                                              icon: Icon(Icons.dark_mode)),
                                          ButtonSegment<ThemeMode>(
                                              value: ThemeMode.system,
                                              label: Text('System'),
                                              icon: Icon(
                                                  Icons.brightness_auto)),
                                        ],
                                        selected: {settings.themeMode},
                                        onSelectionChanged: (newSelection) {
                                          settings
                                              .setThemeMode(newSelection.first);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                                content: Text('Theme updated'),
                                                behavior:
                                                    SnackBarBehavior.floating),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 28),

                  // 3. Menu Header
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Menu Items',
                              style: GoogleFonts.outfit(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('Customize dishes, prices, and categories',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant)),
                        ],
                      ),
                      const Spacer(),
                      OutlinedButton.icon(
                        onPressed: _showAddCategoryDialog,
                        icon: const Icon(Icons.create_new_folder_outlined,
                            size: 18),
                        label: const Text('Add Category'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => _showProductDialog(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Item'),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        tooltip: 'More actions',
                        icon: const Icon(Icons.more_vert),
                        onSelected: (val) {
                          if (val == 'reset') {
                            _confirmResetDefaults();
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'reset',
                            child: Row(
                              children: [
                                Icon(Icons.restore,
                                    size: 18, color: Colors.orange),
                                SizedBox(width: 10),
                                Text('Reset to Defaults'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 4. Menu Categories Filter Bar
          Consumer<MenuProvider>(
            builder: (context, menu, child) {
              if (menu.categories.isEmpty) {
                return const SliverToBoxAdapter(child: SizedBox());
              }
              if (!menu.categories.contains(_selectedCategory)) {
                _selectedCategory = menu.categories.first;
              }

              return SliverToBoxAdapter(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: menu.categories.map((cat) {
                              final selected = cat == _selectedCategory;
                              final count =
                                  menu.itemsByCategory(cat).length;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FilterChip(
                                  label: Text('$cat ($count)',
                                      style: GoogleFonts.inter(
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w400)),
                                  selected: selected,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = cat),
                                  selectedColor: cs.primaryContainer,
                                  showCheckmark: false,
                                  shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(10)),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      if (_selectedCategory.isNotEmpty)
                        IconButton(
                          tooltip: 'Delete category "$_selectedCategory"',
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: Colors.red),
                          onPressed: () =>
                              _confirmDeleteCategory(_selectedCategory),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),

          // 5. Menu Items Grid or Empty State
          Consumer2<MenuProvider, SettingsProvider>(
            builder: (context, menuProvider, settingsProvider, child) {
              if (_selectedCategory.isEmpty &&
                  menuProvider.categories.isNotEmpty) {
                _selectedCategory = menuProvider.categories.first;
              }

              final items = menuProvider.itemsByCategory(_selectedCategory);
              final currencySymbol = settingsProvider.currencySymbol;

              if (items.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome_outlined,
                              size: 56,
                              color:
                                  cs.onSurfaceVariant.withValues(alpha: 0.4)),
                          const SizedBox(height: 16),
                          Text('No items in "$_selectedCategory"',
                              style: GoogleFonts.outfit(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Text('Add items to this category or delete it.',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant)),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: () => _showProductDialog(),
                            icon: const Icon(Icons.add),
                            label: Text('Add Item to $_selectedCategory'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: isWide ? 260 : 200,
                    childAspectRatio: isWide ? 0.74 : 0.72,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = items[index];
                      return Card(
                        key: ValueKey(item.id),
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top row: Item Name + Action icons
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () =>
                                        _showProductDialog(itemToEdit: item),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Icon(Icons.edit_outlined,
                                          size: 18,
                                          color: cs.onSurfaceVariant),
                                    ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => _confirmDeleteItem(item),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(Icons.delete_outline,
                                          size: 18, color: Colors.red),
                                    ),
                                  ),
                                ],
                              ),
                              // Product icon in card
                              Expanded(
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: cs.primaryContainer
                                          .withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      getMenuItemIcon(item.name, item.category),
                                      size: 32,
                                      color: cs.primary,
                                    ),
                                  ),
                                ),
                              ),

                              // Price display + current stock level badge
                              Consumer<InventoryProvider>(
                                builder: (context, invProvider, _) {
                                  final inv =
                                      invProvider.getItemByMenuItemId(item.id);
                                  return Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Price: $currencySymbol${item.price.toStringAsFixed(2)}',
                                        style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: cs.onSurfaceVariant),
                                      ),
                                      if (inv != null && inv.trackStock)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: inv.isOutOfStock
                                                ? Colors.red
                                                    .withValues(alpha: 0.15)
                                                : (inv.isLowStock
                                                    ? Colors.amber
                                                        .withValues(alpha: 0.2)
                                                    : Colors.green.withValues(
                                                        alpha: 0.15)),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            inv.isOutOfStock
                                                ? 'Out'
                                                : (inv.isLowStock
                                                    ? 'Low (${inv.currentStock})'
                                                    : 'Stock: ${inv.currentStock}'),
                                            style: GoogleFonts.inter(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: inv.isOutOfStock
                                                  ? Colors.red.shade800
                                                  : (inv.isLowStock
                                                      ? Colors.amber.shade900
                                                      : Colors.green.shade800),
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.grey
                                                .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'Untracked',
                                            style: GoogleFonts.inter(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.grey.shade700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 40,
                                child: TextFormField(
                                  key: ValueKey('${item.id}_${item.price}'),
                                  initialValue:
                                      item.price.toStringAsFixed(2),
                                  inputFormatters: [NumberInputFormatter.money()],
                                  keyboardType: const TextInputType
                                      .numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    prefixText: currencySymbol,
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 8),
                                  ),
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600),
                                  onChanged: (val) {
                                    final newPrice = parseAmount(val);
                                    final changes = Map<String, double>.from(
                                        _pendingChanges.value);
                                    if (newPrice != null &&
                                        newPrice != item.price) {
                                      changes[item.id] = newPrice;
                                    } else {
                                      changes.remove(item.id);
                                    }
                                    _pendingChanges.value = changes;
                                  },
                                  onFieldSubmitted: (val) {
                                    final newPrice = parseAmount(val);
                                    if (newPrice != null) {
                                      menuProvider.updatePrice(
                                          item.id, newPrice);

                                      final changes = Map<String, double>.from(
                                          _pendingChanges.value);
                                      changes.remove(item.id);
                                      _pendingChanges.value = changes;

                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                              '${item.name} updated to $currencySymbol${newPrice.toStringAsFixed(2)}'),
                                          duration: const Duration(
                                              milliseconds: 1000),
                                          behavior:
                                              SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: items.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
