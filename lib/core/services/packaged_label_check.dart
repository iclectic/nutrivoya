import '../models/food.dart';
import '../models/food_source.dart';
import '../models/nutrient.dart';

/// Problems a crowdsourced packaged label can show.
///
/// The check never rewrites nutrition. It only tells the UI what to ask
/// the person to confirm.
enum LabelIssue {
  missingEnergy,
  impossibleEnergy,
  inconsistentMacros,
  energyMismatch,
}

class LabelCheckResult {
  const LabelCheckResult(this.issues);

  final List<LabelIssue> issues;

  bool get hasIssues => issues.isNotEmpty;
}

/// Flags missing, impossible, or inconsistent packaged nutrition.
///
/// Non-packaged foods are not checked. Missing values stay missing.
class PackagedLabelCheck {
  const PackagedLabelCheck();

  static const double maxPlausibleKcalPer100g = 950;

  LabelCheckResult check(Food food) {
    if (food.source.type != FoodSourceType.packaged) {
      return const LabelCheckResult([]);
    }

    final kcal = food.nutrientPer100g(NutrientCode.energyKcal);
    final protein = food.nutrientPer100g(NutrientCode.proteinG);
    final carbs = food.nutrientPer100g(NutrientCode.carbohydrateG);
    final fat = food.nutrientPer100g(NutrientCode.fatG);
    final issues = <LabelIssue>[];

    if (kcal == null) {
      issues.add(LabelIssue.missingEnergy);
    } else if (kcal < 0 || kcal > maxPlausibleKcalPer100g) {
      issues.add(LabelIssue.impossibleEnergy);
    }

    if (protein != null && carbs != null && fat != null) {
      if (protein + carbs + fat > 110) {
        issues.add(LabelIssue.inconsistentMacros);
      }
      if (kcal != null && kcal >= 0 && kcal <= maxPlausibleKcalPer100g) {
        final atwater = (protein * 4) + (carbs * 4) + (fat * 9);
        final gap = (kcal - atwater).abs();
        if (atwater >= 20 && gap > 40 && gap > atwater * 0.25) {
          issues.add(LabelIssue.energyMismatch);
        }
      }
    }

    return LabelCheckResult(List.unmodifiable(issues));
  }
}
