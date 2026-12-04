import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/food.dart';
import '../../core/models/food_name.dart';
import '../../core/models/food_portion.dart';
import '../../core/models/food_source.dart';
import '../../core/models/nutrient.dart';
import '../../core/models/nutrition_confidence.dart';
import '../../core/storage/local_preferences.dart';
import '../food/data/packaged_food_repository.dart';

/// Foods the person confirmed against a package label.
///
/// Used when Open Food Facts cannot be reached. Values are the ones that
/// were on screen at confirmation — nothing is filled in later.
class VerifiedPackagedStore {
  VerifiedPackagedStore(this._prefs);

  static const storageKey = 'nutrivoya.verified_packaged.v1';

  final LocalPreferences _prefs;

  bool contains(String foodId) => getById(foodId) != null;

  Food? getById(String foodId) {
    final all = _read();
    return all[foodId];
  }

  Food? getByBarcode(String raw) {
    final code = normalizeBarcode(raw);
    if (code == null) return null;
    return getById('off:$code');
  }

  Future<void> remember(Food food) async {
    if (!food.id.startsWith('off:')) return;
    final all = _read();
    all[food.id] = food;
    await _prefs.setString(
      storageKey,
      jsonEncode(all.map((id, food) => MapEntry(id, _encode(food)))),
    );
  }

  Map<String, Food> _read() {
    final raw = _prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (id, value) => MapEntry(
          id,
          _decode((value as Map).cast<String, dynamic>()),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Map<String, dynamic> _encode(Food food) {
    return {
      'id': food.id,
      'canonicalName': food.canonicalName,
      'defaultServingGrams': food.defaultServingGrams,
      'names': food.names
          .map(
            (n) => {
              'name': n.name,
              'languageCode': n.languageCode,
              'nameType': n.nameType.name,
            },
          )
          .toList(),
      'portions': food.portions
          .map((p) => {'name': p.name, 'grams': p.grams})
          .toList(),
      'nutrients': {
        for (final entry in food.nutrientsPer100g.entries)
          entry.key.id: entry.value.amountPer100g,
      },
      'sourceName': food.source.name,
      'reference': food.source.reference,
      'confidence': food.source.confidence.id,
    };
  }

  Food _decode(Map<String, dynamic> json) {
    final nutrients = <NutrientCode, NutrientAmount>{};
    final rawNutrients = (json['nutrients'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    for (final entry in rawNutrients.entries) {
      final code = NutrientCodeX.fromId(entry.key);
      if (code == null) continue;
      nutrients[code] = NutrientAmount(
        code: code,
        amountPer100g: (entry.value as num?)?.toDouble(),
      );
    }
    final names = ((json['names'] as List?) ?? const [])
        .map((raw) {
          final map = (raw as Map).cast<String, dynamic>();
          return FoodName(
            name: map['name'] as String? ?? '',
            languageCode: map['languageCode'] as String?,
            nameType: NameType.values.firstWhere(
              (t) => t.name == map['nameType'],
              orElse: () => NameType.alias,
            ),
          );
        })
        .toList();
    final portions = ((json['portions'] as List?) ?? const [])
        .map((raw) {
          final map = (raw as Map).cast<String, dynamic>();
          return FoodPortion(
            name: map['name'] as String? ?? '100 g',
            grams: (map['grams'] as num?)?.toDouble() ?? 100,
          );
        })
        .toList();
    return Food(
      id: json['id'] as String,
      canonicalName: json['canonicalName'] as String? ?? '',
      foodType: FoodType.single,
      defaultServingGrams: (json['defaultServingGrams'] as num?)?.toDouble(),
      names: names,
      portions: portions,
      nutrientsPer100g: nutrients,
      source: FoodSource(
        type: FoodSourceType.packaged,
        name: json['sourceName'] as String? ?? 'Open Food Facts',
        reference: json['reference'] as String?,
        reviewStatus: ReviewStatus.verified,
        confidence: NutritionConfidence.values.firstWhere(
          (c) => c.id == json['confidence'],
          orElse: () => NutritionConfidence.medium,
        ),
      ),
    );
  }
}

final verifiedPackagedRevisionProvider = StateProvider<int>((ref) => 0);

final verifiedPackagedStoreProvider = Provider<VerifiedPackagedStore>((ref) {
  ref.watch(verifiedPackagedRevisionProvider);
  return VerifiedPackagedStore(ref.watch(localPreferencesSyncProvider));
});
