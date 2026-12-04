import 'package:flutter_test/flutter_test.dart';
import 'package:nutrivoya/core/models/diary_entry.dart';
import 'package:nutrivoya/core/models/meal_type.dart';
import 'package:nutrivoya/core/models/nutrient.dart';
import 'package:nutrivoya/core/models/recipe_ingredient.dart';
import 'package:nutrivoya/core/services/recipe_nutrition_service.dart';
import 'package:nutrivoya/features/food/food_repository.dart';
import 'package:nutrivoya/features/food/food_search_service.dart';

void main() {
  const service = RecipeNutritionService();

  test('a personal recipe is searchable and loggable from its snapshot', () async {
    final recipe = service.build(
      id: 'recipe-1',
      name: "Mum's Chicken Curry",
      servings: 4,
      ingredients: const [
        RecipeIngredient(
          foodId: 'chicken',
          foodName: 'Chicken',
          grams: 400,
          nutrientsPer100g: {
            NutrientCode.energyKcal: 165,
            NutrientCode.proteinG: 31,
          },
        ),
      ],
    );
    final food = recipe.asFood();
    expect(food.id, 'recipe:recipe-1');
    expect(food.nutrientPer100g(NutrientCode.ironMg), isNull);
    expect(food.nutrientPer100g(NutrientCode.energyKcal), isNotNull);

    final repo = CompositeFoodRepository(
      searchService: const FoodSearchService(),
      recipeFoods: () => [food],
    );

    final results = await repo.search("mum's chicken");
    expect(results.map((r) => r.food.id), contains(food.id));

    final loaded = await repo.getById(food.id);
    expect(loaded?.canonicalName, recipe.name);
    expect(
      loaded?.nutrientPer100g(NutrientCode.energyKcal),
      food.nutrientPer100g(NutrientCode.energyKcal),
    );

    final entry = DiaryEntry.fromFood(
      food: loaded!,
      mealType: MealType.dinner,
      grams: loaded.defaultServingGrams!,
    );
    expect(entry.foodId, 'recipe:recipe-1');
    expect(entry.caloriesKcal, isNotNull);
    expect(entry.ironMg, isNull);
    expect(entry.sourceName, 'Personal recipe');
  });

  test('a recipe with no energy stays without invented calories', () async {
    final recipe = service.build(
      id: 'recipe-2',
      name: 'Herb Mix',
      servings: 1,
      ingredients: const [
        RecipeIngredient(
          foodId: 'herbs',
          foodName: 'Herbs',
          grams: 10,
          nutrientsPer100g: {
            NutrientCode.proteinG: 2,
          },
        ),
      ],
    );
    final food = recipe.asFood();
    expect(food.nutrientPer100g(NutrientCode.energyKcal), isNull);

    final entry = DiaryEntry.fromFood(
      food: food,
      mealType: MealType.snacks,
      grams: 10,
    );
    expect(entry.caloriesKcal, isNull);
    expect(entry.proteinG, isNotNull);
  });

  test('unknown recipe ids are not filled from the curated dataset', () async {
    final repo = CompositeFoodRepository(
      searchService: const FoodSearchService(),
      recipeFoods: () => const [],
    );
    expect(await repo.getById('recipe:missing'), isNull);
  });
}
