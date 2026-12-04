import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrivoya/core/database/diary_database.dart';
import 'package:nutrivoya/core/localization/generated/app_localizations.dart';
import 'package:nutrivoya/core/models/food.dart';
import 'package:nutrivoya/core/models/food_name.dart';
import 'package:nutrivoya/core/models/food_search_result.dart';
import 'package:nutrivoya/core/models/food_source.dart';
import 'package:nutrivoya/core/models/nutrient.dart';
import 'package:nutrivoya/core/models/user_profile.dart';
import 'package:nutrivoya/core/storage/local_preferences.dart';
import 'package:nutrivoya/features/barcode/verified_packaged_store.dart';
import 'package:nutrivoya/features/diary/diary_providers.dart';
import 'package:nutrivoya/features/food/food_providers.dart';
import 'package:nutrivoya/features/food/food_repository.dart';
import 'package:nutrivoya/features/food_details/food_details_screen.dart';

Widget _wrap(ProviderContainer container, Widget child) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => child,
      ),
      GoRoute(path: '/home', builder: (context, state) => const Scaffold(body: Text('Home'))),
      GoRoute(path: '/diary', builder: (context, state) => const Scaffold(body: Text('Diary'))),
    ],
  );
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  );
}

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = LocalPreferences(await SharedPreferences.getInstance());
  final db = DiaryDatabase.forTesting(NativeDatabase.memory());
  return ProviderContainer(
    overrides: [
      localPreferencesSyncProvider.overrideWithValue(prefs),
      foodRepositoryProvider.overrideWithValue(LocalFoodRepository()),
      diaryDatabaseProvider.overrideWithValue(db),
    ],
  );
}

void main() {
  Future<void> setLargeScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('food details screen shows name, calories and confidence',
      (tester) async {
    final container = await _container();
    await setLargeScreen(tester);
    await tester.pumpWidget(
      _wrap(container, const FoodDetailsScreen(foodId: 'roti-whole-wheat')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Roti'), findsOneWidget);
    expect(find.textContaining('Estimate confidence'), findsOneWidget);
    expect(find.textContaining('Source'), findsOneWidget);
    expect(find.text('Add to meal'), findsOneWidget);
    container.dispose();
  });

  testWidgets('food details shows no-data message for unknown food',
      (tester) async {
    final container = await _container();
    await tester.pumpWidget(
      _wrap(container, const FoodDetailsScreen(foodId: 'does-not-exist')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nutrition data unavailable'), findsOneWidget);
    container.dispose();
  });

  testWidgets('tapping add to meal opens meal picker', (tester) async {
    final container = await _container();
    await setLargeScreen(tester);
    await tester.pumpWidget(
      _wrap(container, const FoodDetailsScreen(foodId: 'roti-whole-wheat')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add to meal'));
    await tester.pumpAndSettle();

    // The meal picker bottom sheet should show meal type options.
    expect(find.text('Add to which meal?'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    container.dispose();
  });

  testWidgets('selecting a meal logs the entry and shows snackbar',
      (tester) async {
    final container = await _container();
    await setLargeScreen(tester);
    await tester.pumpWidget(
      _wrap(container, const FoodDetailsScreen(foodId: 'roti-whole-wheat')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add to meal'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();

    // Should show the "added to" snackbar.
    expect(find.textContaining('added to'), findsOneWidget);
    container.dispose();
  });

  testWidgets('packaged food stays locked until the label is confirmed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = LocalPreferences(await SharedPreferences.getInstance());
    final db = DiaryDatabase.forTesting(NativeDatabase.memory());
    final food = Food(
      id: 'off:3017620422003',
      canonicalName: 'Nutella',
      foodType: FoodType.single,
      names: [FoodName(name: 'Nutella')],
      nutrientsPer100g: {
        NutrientCode.energyKcal: const NutrientAmount(
          code: NutrientCode.energyKcal,
          amountPer100g: 539,
        ),
      },
      source: const FoodSource(
        type: FoodSourceType.packaged,
        name: 'Open Food Facts',
        reference: '3017620422003',
      ),
    );
    final container = ProviderContainer(
      overrides: [
        localPreferencesSyncProvider.overrideWithValue(prefs),
        foodRepositoryProvider.overrideWithValue(_FixedFoodRepository(food)),
        diaryDatabaseProvider.overrideWithValue(db),
      ],
    );
    await setLargeScreen(tester);
    await tester.pumpWidget(
      _wrap(container, const FoodDetailsScreen(foodId: 'off:3017620422003')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Check the package label'), findsOneWidget);
    FilledButton button() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Add to meal'),
        );
    expect(button().onPressed, isNull);

    await tester.tap(find.text('I checked this label'));
    await tester.pumpAndSettle();

    expect(button().onPressed, isNotNull);
    expect(
      container.read(verifiedPackagedStoreProvider).contains(food.id),
      isTrue,
    );
    final stored =
        container.read(verifiedPackagedStoreProvider).getById(food.id);
    expect(stored?.nutrientPer100g(NutrientCode.energyKcal), 539);
    container.dispose();
  });
}

class _FixedFoodRepository implements FoodRepository {
  _FixedFoodRepository(this.food);

  final Food food;

  @override
  Future<Food?> getById(String id) async => id == food.id ? food : null;

  @override
  Future<List<FoodSearchResult>> search(
    String query, {
    UserProfile? profile,
    Set<String> recentFoodIds = const <String>{},
  }) async =>
      const [];
}
