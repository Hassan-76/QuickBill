import 'package:flutter/material.dart';
import '../models/kitchen.dart';
import '../services/kitchen_repository.dart';

/// Ingredients, recipes, deal contents and item costs for the Kitchen screen.
class KitchenProvider with ChangeNotifier {
  List<Ingredient> _ingredients = [];
  Map<String, List<RecipeLine>> _recipes = {};
  Map<String, List<DealComponent>> _deals = {};
  Map<String, double?> _costs = {};
  bool _loading = false;

  late final Future<void> ready;

  KitchenProvider() {
    ready = reload();
  }

  List<Ingredient> get ingredients => _ingredients;
  List<Ingredient> get lowIngredients =>
      _ingredients.where((i) => i.isLow).toList();
  bool get isLoading => _loading;

  Ingredient? ingredient(String id) {
    for (final i in _ingredients) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<RecipeLine> recipeFor(String menuItemId) => _recipes[menuItemId] ?? const [];
  List<DealComponent> dealFor(String dealId) => _deals[dealId] ?? const [];

  /// Cost of one item (manual cost, else recipe/deal cost). Null = unknown.
  double? costOf(String menuItemId) => _costs[menuItemId];

  /// Recipe cost alone (ignores any manual cost). Null = unknown.
  double? recipeCostOf(String menuItemId) => KitchenRepository.recipeCost(
      _recipes[menuItemId], {for (final i in _ingredients) i.id: i.costPerUnit});

  Future<void> reload() async {
    _loading = true;
    notifyListeners();
    try {
      _ingredients = await KitchenRepository.ingredients();
      _recipes = await KitchenRepository.allRecipes();
      _deals = await KitchenRepository.allDeals();
      _costs = await KitchenRepository.effectiveCosts();
    } catch (e) {
      debugPrint('Error loading kitchen data: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> addIngredient({
    required String name,
    required String unit,
    double openingStock = 0,
    double lowStockThreshold = 0,
    double? costPerUnit,
  }) async {
    await KitchenRepository.addIngredient(
        name: name,
        unit: unit,
        openingStock: openingStock,
        lowStockThreshold: lowStockThreshold,
        costPerUnit: costPerUnit);
    await reload();
  }

  Future<void> updateIngredient({
    required String id,
    required String name,
    required String unit,
    required double lowStockThreshold,
    double? costPerUnit,
  }) async {
    await KitchenRepository.updateIngredient(
        id: id,
        name: name,
        unit: unit,
        lowStockThreshold: lowStockThreshold,
        costPerUnit: costPerUnit);
    await reload();
  }

  Future<void> removeIngredient(String id) async {
    await KitchenRepository.removeIngredient(id);
    await reload();
  }

  Future<void> restock(String id, double qty, {double? totalPrice, String note = ''}) async {
    await KitchenRepository.restock(id, qty, totalPrice: totalPrice, note: note);
    await reload();
  }

  Future<void> adjust(String id, double newStock,
      {String type = 'adjustment', String note = ''}) async {
    await KitchenRepository.adjust(id, newStock, type: type, note: note);
    await reload();
  }

  Future<void> recordWaste(String id, double amount, {String note = ''}) async {
    await KitchenRepository.recordWaste(id, amount, note: note);
    await reload();
  }

  Future<void> setRecipe(String menuItemId, Map<String, double> lines) async {
    await KitchenRepository.setRecipe(menuItemId, lines);
    await reload();
  }

  Future<void> setDealComponents(String dealId, Map<String, int> parts) async {
    await KitchenRepository.setDealComponents(dealId, parts);
    await reload();
  }

  Future<void> convertToDeal(String menuItemId) async {
    await KitchenRepository.convertToDeal(menuItemId);
    await reload();
  }

  Future<void> convertToDish(String menuItemId) async {
    await KitchenRepository.convertToDish(menuItemId);
    await reload();
  }

  Future<List<IngredientTransaction>> history(String ingredientId) =>
      KitchenRepository.history(ingredientId);
}
