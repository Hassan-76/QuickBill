import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/kitchen.dart';
import '../models/menu_item.dart';
import '../providers/kitchen_provider.dart';
import '../providers/menu_provider.dart';
import '../providers/settings_provider.dart';
import 'inventory_screen.dart';

/// Kitchen: ingredient stock, recipes and costs, and dish-level stock.
/// PIN-gated by the app shell.
class KitchenScreen extends StatefulWidget {
  const KitchenScreen({super.key});

  @override
  State<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  @override
  void initState() {
    super.initState();
    // Menu edits (new dishes, price changes) happen elsewhere; refresh costs.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<KitchenProvider>().reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(
              key: Key('kitchenTabs'),
              tabs: [
                Tab(icon: Icon(Icons.egg_alt_outlined), text: 'Ingredients'),
                Tab(icon: Icon(Icons.menu_book_outlined), text: 'Recipes & Costs'),
                Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Dish Stock'),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                IngredientsTab(),
                RecipesTab(),
                InventoryScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String fmtQty(double v) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  final s = v.toStringAsFixed(3);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// For a field the owner can edit: enough decimals that small prices, such
/// as Rs 0.0044 per g, aren't rounded away.
String fmtExact(double v) =>
    v.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');

/// The number typed in [c], or [original] exactly if the text wasn't changed.
double? _edited(TextEditingController c, double? original) =>
    original != null && c.text == fmtExact(original) ? original : _parse(c.text);

String fmtMoney(String currency, double v) =>
    '$currency${v.toStringAsFixed(v >= 100 ? 0 : 2)}';

final _decimal = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,6}'))];

double? _parse(String s) {
  final v = double.tryParse(s.trim());
  return (v == null || v.isNaN || v.isInfinite) ? null : v;
}

void _snack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? Colors.red.shade800 : null,
    ));
}

String _errorText(Object e) =>
    e is ArgumentError ? '${e.message}' : 'Something went wrong: $e';

// ===========================================================================
// Ingredients
// ===========================================================================

class IngredientsTab extends StatefulWidget {
  const IngredientsTab({super.key});

  @override
  State<IngredientsTab> createState() => _IngredientsTabState();
}

class _IngredientsTabState extends State<IngredientsTab> {
  String _query = '';
  bool _lowOnly = false;

  @override
  Widget build(BuildContext context) {
    final kitchen = context.watch<KitchenProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final scheme = Theme.of(context).colorScheme;
    var list = kitchen.ingredients;
    if (_query.isNotEmpty) {
      list = list
          .where((i) => i.name.toLowerCase().contains(_query.toLowerCase()))
          .toList();
    }
    if (_lowOnly) list = list.where((i) => i.isLow).toList();
    final lowCount = kitchen.lowIngredients.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addIngredient'),
        onPressed: () => _editIngredient(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Ingredient'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search ingredients',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                const SizedBox(width: 12),
                FilterChip(
                  label: Text('Low ($lowCount)'),
                  selected: _lowOnly,
                  onSelected: (v) => setState(() => _lowOnly = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      kitchen.ingredients.isEmpty
                          ? 'No ingredients yet. Add what your kitchen buys\n(chicken, rice, oil...) to track stock and dish costs.'
                          : 'No matching ingredients.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final ing = list[i];
                      final color = ing.isOut
                          ? scheme.error
                          : ing.isLow
                              ? Colors.amber.shade800
                              : scheme.onSurfaceVariant;
                      return ListTile(
                        key: Key('ingredient_${ing.id}'),
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.15),
                          child: Icon(
                            ing.isLow ? Icons.warning_amber_rounded : Icons.egg_alt_outlined,
                            color: color,
                          ),
                        ),
                        title: Text(ing.name),
                        subtitle: Text([
                          'Low at ${fmtQty(ing.lowStockThreshold)} ${ing.unit}',
                          if (ing.costPerUnit != null)
                            '${fmtMoney(currency, ing.costPerUnit!)} / ${ing.unit}'
                          else
                            'no price',
                        ].join(' • ')),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${fmtQty(ing.currentStock)} ${ing.unit}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: color,
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Restock',
                              icon: const Icon(Icons.add_shopping_cart),
                              onPressed: () => _restock(context, ing),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                switch (v) {
                                  case 'count':
                                    _setCount(context, ing, 'adjustment');
                                  case 'waste':
                                    _setCount(context, ing, 'waste');
                                  case 'edit':
                                    _editIngredient(context, ing);
                                  case 'history':
                                    _history(context, ing);
                                  case 'remove':
                                    _remove(context, ing);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'count', child: Text('Set counted stock')),
                                PopupMenuItem(value: 'waste', child: Text('Record waste')),
                                PopupMenuItem(value: 'edit', child: Text('Edit details')),
                                PopupMenuItem(value: 'history', child: Text('History')),
                                PopupMenuItem(value: 'remove', child: Text('Remove')),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _editIngredient(BuildContext context, Ingredient? ing) async {
    final kitchen = context.read<KitchenProvider>();
    final name = TextEditingController(text: ing?.name ?? '');
    final stock = TextEditingController();
    final low = TextEditingController(
        text: ing == null ? '' : fmtExact(ing.lowStockThreshold));
    final cost = TextEditingController(
        text: ing?.costPerUnit == null ? '' : fmtExact(ing!.costPerUnit!));
    var unit = ing?.unit ?? IngredientUnit.kg;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ing == null ? 'Add ingredient' : 'Edit ${ing.name}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('ingredientName'),
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'Counted in'),
                  items: [
                    for (final u in IngredientUnit.all)
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => setLocal(() {
                    if (v == null) return;
                    // Keep the amounts meaning the same in the new unit.
                    final f = IngredientUnit.factor(unit, v);
                    final l = _parse(low.text), c = _parse(cost.text);
                    if (f != null && l != null) low.text = fmtExact(l * f);
                    if (f != null && c != null) cost.text = fmtExact(c / f);
                    unit = v;
                  }),
                ),
                if (ing != null && unit != ing.unit)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(IngredientUnit.factor(ing.unit, unit) == null
                        ? '${ing.unit} can\'t be converted to $unit. This only '
                            'works for an ingredient that hasn\'t been used yet.'
                        : 'Stock, recipes and history will be converted from '
                            '${ing.unit} to $unit.'),
                  ),
                if (ing == null) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: stock,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: _decimal,
                    decoration: const InputDecoration(labelText: 'Stock now (optional)'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: low,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: _decimal,
                  decoration: const InputDecoration(labelText: 'Warn when below'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: _decimal,
                  decoration: InputDecoration(labelText: 'Price per $unit (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    try {
      if (ing == null) {
        await kitchen.addIngredient(
          name: name.text,
          unit: unit,
          openingStock: _parse(stock.text) ?? 0,
          lowStockThreshold: _parse(low.text) ?? 0,
          costPerUnit: _parse(cost.text),
        );
      } else {
        await kitchen.updateIngredient(
          id: ing.id,
          name: name.text,
          unit: unit,
          lowStockThreshold: (unit == ing.unit
                  ? _edited(low, ing.lowStockThreshold)
                  : _parse(low.text)) ??
              0,
          costPerUnit: unit == ing.unit
              ? _edited(cost, ing.costPerUnit)
              : _parse(cost.text),
        );
      }
    } catch (e) {
      if (context.mounted) _snack(context, _errorText(e), error: true);
    }
  }

  Future<void> _restock(BuildContext context, Ingredient ing) async {
    final kitchen = context.read<KitchenProvider>();
    final currency = context.read<SettingsProvider>().currencySymbol;
    final qty = TextEditingController();
    final price = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Restock ${ing.name}'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('restockQty'),
                controller: qty,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                decoration: InputDecoration(labelText: 'Quantity received (${ing.unit})'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                decoration: InputDecoration(
                  labelText: 'Total paid (${currency.trim()}, optional)',
                  helperText: 'Updates the price per ${ing.unit} used for dish costs',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add stock')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final q = _parse(qty.text);
    if (q == null || q <= 0) {
      _snack(context, 'Enter a quantity more than 0.', error: true);
      return;
    }
    try {
      await kitchen.restock(ing.id, q, totalPrice: _parse(price.text));
      if (context.mounted) {
        _snack(context, 'Added ${fmtQty(q)} ${ing.unit} of ${ing.name}.');
      }
    } catch (e) {
      if (context.mounted) _snack(context, _errorText(e), error: true);
    }
  }

  Future<void> _setCount(BuildContext context, Ingredient ing, String type) async {
    final kitchen = context.read<KitchenProvider>();
    final ctrl = TextEditingController(
        text: type == 'adjustment' ? fmtExact(ing.currentStock < 0 ? 0 : ing.currentStock) : '');
    final note = TextEditingController();
    final waste = type == 'waste';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(waste ? 'Record waste: ${ing.name}' : 'Counted stock: ${ing.name}'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Now: ${fmtQty(ing.currentStock)} ${ing.unit}'),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                decoration: InputDecoration(
                    labelText: waste
                        ? 'Amount thrown away (${ing.unit})'
                        : 'Amount actually in the kitchen (${ing.unit})'),
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final v = _parse(ctrl.text);
    if (v == null || v < 0 || (waste && v == 0)) {
      _snack(
          context,
          waste
              ? 'Enter the amount thrown away (more than 0).'
              : 'Enter a number (0 or more).',
          error: true);
      return;
    }
    try {
      final noteText = note.text.trim();
      if (waste) {
        await kitchen.recordWaste(ing.id, v, note: noteText);
      } else {
        await kitchen.adjust(ing.id, v, type: type, note: noteText);
      }
    } catch (e) {
      if (context.mounted) _snack(context, _errorText(e), error: true);
    }
  }

  Future<void> _history(BuildContext context, Ingredient ing) async {
    final kitchen = context.read<KitchenProvider>();
    final rows = await kitchen.history(ing.id);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${ing.name}: history'),
        content: SizedBox(
          width: 480,
          height: 420,
          child: rows.isEmpty
              ? const Center(child: Text('No movements yet.'))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final t = rows[i];
                    final sign = t.quantity >= 0 ? '+' : '';
                    return ListTile(
                      dense: true,
                      title: Text('${t.type}  $sign${fmtQty(t.quantity)} ${ing.unit}'),
                      subtitle: Text(
                          '${t.createdAt.toString().substring(0, 16)} • ${t.note}'),
                      trailing: Text('→ ${fmtQty(t.newStock)}'),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, Ingredient ing) async {
    final kitchen = context.read<KitchenProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${ing.name}?'),
        content: const Text(
            'Dishes that use it will show an unknown cost until you update '
            'their recipes. Its history is kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await kitchen.removeIngredient(ing.id);
  }
}

// ===========================================================================
// Recipes & costs
// ===========================================================================

class RecipesTab extends StatelessWidget {
  const RecipesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    final kitchen = context.watch<KitchenProvider>();
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final scheme = Theme.of(context).colorScheme;
    final cats = menu.categories;

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Text(
            'Cost comes from the recipe and ingredient prices, unless you type a '
            'cost yourself. Deals add up the cost of what is inside them.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
        for (final cat in cats) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
            child: Text(cat,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          for (final item in menu.itemsByCategory(cat))
            _CostRow(item: item, kitchen: kitchen, currency: currency),
        ],
      ],
    );
  }
}

class _CostRow extends StatelessWidget {
  const _CostRow({required this.item, required this.kitchen, required this.currency});

  final MenuItem item;
  final KitchenProvider kitchen;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final cost = kitchen.costOf(item.id);
    final margin = cost == null || item.price <= 0
        ? null
        : (item.price - cost) / item.price * 100;
    final scheme = Theme.of(context).colorScheme;
    final marginColor = margin == null
        ? scheme.onSurfaceVariant
        : margin < 30
            ? scheme.error
            : margin < 50
                ? Colors.amber.shade800
                : Colors.green.shade700;
    final detail = item.isDeal
        ? '${kitchen.dealFor(item.id).length} items inside'
        : kitchen.recipeFor(item.id).isEmpty
            ? 'no recipe'
            : kitchen.recipeFor(item.id).any((l) => kitchen.ingredient(l.ingredientId) == null)
                ? 'uses a removed ingredient: update the recipe'
                : '${kitchen.recipeFor(item.id).length} ingredients';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: ListTile(
        key: Key('cost_${item.id}'),
        leading: Icon(item.isDeal ? Icons.local_offer_outlined : Icons.restaurant),
        title: Text(item.name),
        subtitle: Text([
          detail,
          if (item.cost != null) 'manual cost',
        ].join(' • ')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Price ${fmtMoney(currency, item.price)}'),
                Text(cost == null ? 'Cost ?' : 'Cost ${fmtMoney(currency, cost)}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 64,
              child: Text(
                margin == null ? '—' : '${margin.toStringAsFixed(0)}%',
                textAlign: TextAlign.end,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16, color: marginColor),
              ),
            ),
          ],
        ),
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => item.isDeal
              ? DealEditorDialog(item: item)
              : RecipeEditorDialog(item: item),
        ),
      ),
    );
  }
}

/// Edit a dish's recipe and optional manual cost; or turn it into a deal.
class RecipeEditorDialog extends StatefulWidget {
  const RecipeEditorDialog({super.key, required this.item});
  final MenuItem item;

  @override
  State<RecipeEditorDialog> createState() => _RecipeEditorDialogState();
}

class _RecipeEditorDialogState extends State<RecipeEditorDialog> {
  late final List<(String, TextEditingController)> _lines;
  late final TextEditingController _manualCost;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final kitchen = context.read<KitchenProvider>();
    _lines = [
      for (final l in kitchen.recipeFor(widget.item.id))
        (l.ingredientId, TextEditingController(text: fmtExact(l.quantity))),
    ];
    _manualCost = TextEditingController(
        text: widget.item.cost == null ? '' : fmtExact(widget.item.cost!));
  }

  @override
  Widget build(BuildContext context) {
    final kitchen = context.watch<KitchenProvider>();
    final currency = context.read<SettingsProvider>().currencySymbol;
    final used = _lines.map((l) => l.$1).toSet();
    final available =
        kitchen.ingredients.where((i) => !used.contains(i.id)).toList();

    double? liveCost = 0;
    for (final (id, ctrl) in _lines) {
      final ing = kitchen.ingredient(id);
      final q = _parse(ctrl.text) ?? 0;
      if (ing?.costPerUnit == null) {
        liveCost = null;
        break;
      }
      liveCost = liveCost! + ing!.costPerUnit! * q;
    }
    if (_lines.isEmpty) liveCost = null;

    return AlertDialog(
      title: Text('Recipe: ${widget.item.name}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ingredients used to make ONE of this dish:'),
              const SizedBox(height: 8),
              for (var i = 0; i < _lines.length; i++)
                Builder(builder: (_) {
                  final (id, ctrl) = _lines[i];
                  final ing = kitchen.ingredient(id);
                  return Row(
                    children: [
                      Expanded(child: Text(ing?.name ?? '(removed ingredient)')),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: ctrl,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: _decimal,
                          decoration: InputDecoration(
                              isDense: true, suffixText: ing?.unit ?? ''),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _lines.removeAt(i)),
                      ),
                    ],
                  );
                }),
              if (available.isNotEmpty)
                DropdownButton<String>(
                  key: const Key('addRecipeLine'),
                  hint: const Text('+ Add ingredient'),
                  value: null,
                  isExpanded: true,
                  items: [
                    for (final ing in available)
                      DropdownMenuItem(
                          value: ing.id, child: Text('${ing.name} (${ing.unit})')),
                  ],
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() => _lines.add((id, TextEditingController())));
                  },
                )
              else if (kitchen.ingredients.isEmpty)
                const Text('Add ingredients in the Ingredients tab first.'),
              const Divider(height: 24),
              Text(liveCost == null
                  ? 'Recipe cost: unknown (needs a recipe and a price for every ingredient)'
                  : 'Recipe cost: ${fmtMoney(currency, liveCost)}'),
              const SizedBox(height: 8),
              TextField(
                controller: _manualCost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                decoration: const InputDecoration(
                  labelText: 'Or type a cost yourself (optional)',
                  helperText: 'Leave empty to use the recipe cost',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _convertToDeal,
          child: const Text('Make this a deal'),
        ),
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }

  Future<void> _save() async {
    final lines = <String, double>{};
    for (final (id, ctrl) in _lines) {
      final q = _parse(ctrl.text);
      if (q == null || q <= 0) {
        _snack(context, 'Every ingredient needs a quantity more than 0.', error: true);
        return;
      }
      lines[id] = q;
    }
    final manual = _manualCost.text.trim().isEmpty ? null : _edited(_manualCost, widget.item.cost);
    if (_manualCost.text.trim().isNotEmpty && manual == null) {
      _snack(context, 'The cost must be a number.', error: true);
      return;
    }
    setState(() => _saving = true);
    final kitchen = context.read<KitchenProvider>();
    final menu = context.read<MenuProvider>();
    try {
      await kitchen.setRecipe(widget.item.id, lines);
      await menu.setCost(widget.item.id, manual);
      await kitchen.reload();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(context, _errorText(e), error: true);
      }
    }
  }

  Future<void> _convertToDeal() async {
    final ok = await _confirmConvert(
      context,
      title: 'Make "${widget.item.name}" a deal?',
      message: _lines.isEmpty
          ? 'You choose what the deal contains next.'
          : 'Its recipe will be removed. A deal uses the recipes of the items '
              'inside it, which you choose next.',
      action: 'Make it a deal',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final menu = context.read<MenuProvider>();
    final kitchen = context.read<KitchenProvider>();
    final nav = Navigator.of(context);
    try {
      await kitchen.convertToDeal(widget.item.id);
      await menu.reload();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(context, _errorText(e), error: true);
      }
      return;
    }
    if (!mounted) return;
    final updated = menu.byId(widget.item.id);
    nav.pop();
    if (updated != null) {
      await showDialog<void>(
          context: nav.context, builder: (_) => DealEditorDialog(item: updated));
    }
  }
}

/// Asks before switching an item between dish and deal.
Future<bool> _confirmConvert(BuildContext context,
        {required String title,
        required String message,
        required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              key: const Key('confirmConvert'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Edit what a deal contains.
class DealEditorDialog extends StatefulWidget {
  const DealEditorDialog({super.key, required this.item});
  final MenuItem item;

  @override
  State<DealEditorDialog> createState() => _DealEditorDialogState();
}

class _DealEditorDialogState extends State<DealEditorDialog> {
  late final Map<String, int> _parts;
  late final TextEditingController _manualCost;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _parts = {
      for (final c in context.read<KitchenProvider>().dealFor(widget.item.id))
        c.menuItemId: c.quantity,
    };
    _manualCost = TextEditingController(
        text: widget.item.cost == null ? '' : fmtExact(widget.item.cost!));
  }

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuProvider>();
    final kitchen = context.watch<KitchenProvider>();
    final currency = context.read<SettingsProvider>().currencySymbol;
    final dishes =
        menu.items.where((i) => !i.isDeal && i.id != widget.item.id).toList();
    final available = dishes.where((d) => !_parts.containsKey(d.id)).toList();

    double? partsCost = _parts.isEmpty ? null : 0;
    var partsPrice = 0.0;
    for (final e in _parts.entries) {
      final c = kitchen.costOf(e.key);
      partsPrice += (menu.byId(e.key)?.price ?? 0) * e.value;
      if (c == null) {
        partsCost = null;
      } else if (partsCost != null) {
        partsCost += c * e.value;
      }
    }

    return AlertDialog(
      title: Text('Deal: ${widget.item.name}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('What one deal contains:'),
              const SizedBox(height: 8),
              for (final e in _parts.entries.toList())
                Row(
                  children: [
                    Expanded(child: Text(menu.byId(e.key)?.name ?? '(removed item)')),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() {
                        if (e.value <= 1) {
                          _parts.remove(e.key);
                        } else {
                          _parts[e.key] = e.value - 1;
                        }
                      }),
                    ),
                    Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => setState(() => _parts[e.key] = e.value + 1),
                    ),
                  ],
                ),
              if (available.isNotEmpty)
                DropdownButton<String>(
                  key: const Key('addDealPart'),
                  hint: const Text('+ Add item'),
                  value: null,
                  isExpanded: true,
                  items: [
                    for (final d in available)
                      DropdownMenuItem(value: d.id, child: Text(d.name)),
                  ],
                  onChanged: (id) {
                    if (id != null) setState(() => _parts[id] = 1);
                  },
                ),
              const Divider(height: 24),
              Text('Bought separately: ${fmtMoney(currency, partsPrice)}'
                  '   •   Deal price: ${fmtMoney(currency, widget.item.price)}'),
              if (partsPrice > 0)
                Text('Customer saves '
                    '${fmtMoney(currency, partsPrice - widget.item.price)}'),
              Text(partsCost == null
                  ? 'Cost: unknown (an item inside has no cost)'
                  : 'Cost: ${fmtMoney(currency, partsCost)}'),
              const SizedBox(height: 8),
              TextField(
                controller: _manualCost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                decoration: const InputDecoration(
                  labelText: 'Or type a cost yourself (optional)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _convertToDish,
          child: const Text('Make this a dish'),
        ),
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }

  Future<void> _convertToDish() async {
    final ok = await _confirmConvert(
      context,
      title: 'Make "${widget.item.name}" a dish?',
      message: _parts.isEmpty
          ? 'You can add a recipe to it afterwards.'
          : 'Its list of contents will be removed. You can add a recipe to it '
              'afterwards.',
      action: 'Make it a dish',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final menu = context.read<MenuProvider>();
    try {
      await context.read<KitchenProvider>().convertToDish(widget.item.id);
      await menu.reload();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(context, _errorText(e), error: true);
      }
    }
  }

  Future<void> _save() async {
    final manual = _manualCost.text.trim().isEmpty ? null : _edited(_manualCost, widget.item.cost);
    setState(() => _saving = true);
    final kitchen = context.read<KitchenProvider>();
    final menu = context.read<MenuProvider>();
    try {
      await kitchen.setDealComponents(widget.item.id, Map.of(_parts));
      await menu.setCost(widget.item.id, manual);
      await kitchen.reload();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(context, _errorText(e), error: true);
      }
    }
  }
}
