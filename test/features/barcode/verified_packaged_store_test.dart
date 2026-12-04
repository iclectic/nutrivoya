import 'package:flutter_test/flutter_test.dart';
import 'package:nutrivoya/core/errors/app_error.dart';
import 'package:nutrivoya/core/models/food.dart';
import 'package:nutrivoya/core/models/food_name.dart';
import 'package:nutrivoya/core/models/food_portion.dart';
import 'package:nutrivoya/core/models/food_source.dart';
import 'package:nutrivoya/core/models/nutrient.dart';
import 'package:nutrivoya/core/models/nutrition_confidence.dart';
import 'package:nutrivoya/core/storage/local_preferences.dart';
import 'package:nutrivoya/features/barcode/offline_verified_packaged_repository.dart';
import 'package:nutrivoya/features/barcode/verified_packaged_store.dart';
import 'package:nutrivoya/features/food/data/packaged_food_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Food _sample({double? kcal = 539}) {
  return Food(
    id: 'off:3017620422003',
    canonicalName: 'Nutella (Ferrero)',
    foodType: FoodType.single,
    defaultServingGrams: 15,
    names: [FoodName(name: 'Nutella', languageCode: 'en')],
    portions: const [FoodPortion(name: '1 tbsp', grams: 15)],
    nutrientsPer100g: {
      NutrientCode.energyKcal: NutrientAmount(
        code: NutrientCode.energyKcal,
        amountPer100g: kcal,
      ),
      NutrientCode.proteinG: const NutrientAmount(
        code: NutrientCode.proteinG,
        amountPer100g: 6.3,
      ),
    },
    source: const FoodSource(
      type: FoodSourceType.packaged,
      name: 'Open Food Facts',
      reference: '3017620422003',
      confidence: NutritionConfidence.medium,
    ),
  );
}

class _Remote implements PackagedFoodRepository {
  _Remote({this.food, this.error});
  final Food? food;
  final Object? error;
  int calls = 0;

  @override
  Future<Food?> lookupBarcode(String barcode) async {
    calls++;
    final thrown = error;
    if (thrown != null) throw thrown;
    return food;
  }
}

void main() {
  late LocalPreferences prefs;
  late VerifiedPackagedStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = LocalPreferences(await SharedPreferences.getInstance());
    store = VerifiedPackagedStore(prefs);
  });

  test('remember round-trips the values that were on screen', () async {
    final food = _sample();
    await store.remember(food);
    final loaded = VerifiedPackagedStore(prefs).getByBarcode('3017620422003');
    expect(loaded, isNotNull);
    expect(loaded!.canonicalName, 'Nutella (Ferrero)');
    expect(loaded.displayName, 'Nutella');
    expect(loaded.defaultServingGrams, 15);
    expect(loaded.portions.single.grams, 15);
    expect(loaded.nutrientPer100g(NutrientCode.energyKcal), 539);
    expect(loaded.nutrientPer100g(NutrientCode.proteinG), 6.3);
    expect(loaded.nutrientPer100g(NutrientCode.fatG), isNull);
    expect(loaded.source.reviewStatus, ReviewStatus.verified);
  });

  test('network failure returns the confirmed food', () async {
    await store.remember(_sample());
    final remote = _Remote(error: const NetworkError('barcodeNetworkError'));
    final repo = OfflineVerifiedPackagedRepository(remote: remote, store: store);
    final food = await repo.lookupBarcode('3017620422003');
    expect(food?.id, 'off:3017620422003');
    expect(remote.calls, 1);
  });

  test('network failure with nothing confirmed still throws', () async {
    final remote = _Remote(error: const NetworkError('barcodeNetworkError'));
    final repo = OfflineVerifiedPackagedRepository(remote: remote, store: store);
    expect(
      () => repo.lookupBarcode('3017620422003'),
      throwsA(isA<NetworkError>()),
    );
  });

  test('a remote miss does not invent a cached food', () async {
    await store.remember(_sample());
    final remote = _Remote();
    final repo = OfflineVerifiedPackagedRepository(remote: remote, store: store);
    expect(await repo.lookupBarcode('3017620422003'), isNull);
  });

  test('a live remote result is preferred over the cache', () async {
    await store.remember(_sample());
    final live = _sample(kcal: 500);
    final remote = _Remote(food: live);
    final repo = OfflineVerifiedPackagedRepository(remote: remote, store: store);
    final food = await repo.lookupBarcode('3017620422003');
    expect(food?.nutrientPer100g(NutrientCode.energyKcal), 500);
  });

  test('account wipe removes confirmed packaged foods', () async {
    await store.remember(_sample());
    await prefs.clearUserData();
    expect(VerifiedPackagedStore(prefs).contains('off:3017620422003'), isFalse);
  });
}
