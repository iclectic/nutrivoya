import 'package:flutter_test/flutter_test.dart';
import 'package:nutrivoya/core/models/food.dart';
import 'package:nutrivoya/core/models/food_source.dart';
import 'package:nutrivoya/core/models/nutrient.dart';
import 'package:nutrivoya/core/services/packaged_label_check.dart';

Food _food({
  FoodSourceType type = FoodSourceType.packaged,
  double? kcal,
  double? protein,
  double? carbs,
  double? fat,
}) {
  NutrientAmount? amount(NutrientCode code, double? value) => value == null
      ? null
      : NutrientAmount(code: code, amountPer100g: value);
  final nutrients = <NutrientCode, NutrientAmount>{};
  void put(NutrientCode code, double? value) {
    final item = amount(code, value);
    if (item != null) nutrients[code] = item;
  }

  put(NutrientCode.energyKcal, kcal);
  put(NutrientCode.proteinG, protein);
  put(NutrientCode.carbohydrateG, carbs);
  put(NutrientCode.fatG, fat);
  return Food(
    id: 'off:12345678',
    canonicalName: 'Sample bar',
    foodType: FoodType.single,
    nutrientsPer100g: nutrients,
    source: FoodSource(type: type, name: 'Open Food Facts'),
  );
}

void main() {
  const check = PackagedLabelCheck();

  test('curated foods are not flagged', () {
    final result = check.check(_food(type: FoodSourceType.nutrivoyaCurated));
    expect(result.issues, isEmpty);
  });

  test('missing energy is flagged and not invented', () {
    final food = _food(protein: 10, carbs: 20, fat: 5);
    final result = check.check(food);
    expect(result.issues, [LabelIssue.missingEnergy]);
    expect(food.nutrientPer100g(NutrientCode.energyKcal), isNull);
  });

  test('impossible energy is flagged', () {
    expect(
      check.check(_food(kcal: 1200)).issues,
      contains(LabelIssue.impossibleEnergy),
    );
    expect(
      check.check(_food(kcal: -1)).issues,
      contains(LabelIssue.impossibleEnergy),
    );
  });

  test('macros above 110 g per 100 g are flagged only when all three exist', () {
    expect(
      check.check(_food(kcal: 400, protein: 40, carbs: 40, fat: 40)).issues,
      contains(LabelIssue.inconsistentMacros),
    );
    expect(
      check.check(_food(kcal: 400, protein: 80, carbs: 80)).issues,
      isNot(contains(LabelIssue.inconsistentMacros)),
    );
  });

  test('atwater mismatch needs kcal and all three macros', () {
    final mismatch = check.check(
      _food(kcal: 100, protein: 20, carbs: 20, fat: 20),
    );
    expect(mismatch.issues, contains(LabelIssue.energyMismatch));

    final aligned = check.check(
      _food(kcal: 340, protein: 20, carbs: 20, fat: 20),
    );
    expect(aligned.issues, isNot(contains(LabelIssue.energyMismatch)));

    final incomplete = check.check(_food(kcal: 100, protein: 20, fat: 20));
    expect(incomplete.issues, isNot(contains(LabelIssue.energyMismatch)));
  });

  test('a plausible complete label has no issues', () {
    final result = check.check(
      _food(kcal: 250, protein: 10, carbs: 30, fat: 8),
    );
    expect(result.hasIssues, isFalse);
  });
}
