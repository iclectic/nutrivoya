import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nutrivoya/core/localization/generated/app_localizations.dart';
import 'package:nutrivoya/core/models/nutrient.dart';
import 'package:nutrivoya/core/models/recipe_ingredient.dart';
import 'package:nutrivoya/core/services/recipe_nutrition_service.dart';
import 'package:nutrivoya/core/storage/local_preferences.dart';
import 'package:nutrivoya/features/recipes/recipe_details_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('recipe details opens food logging and keeps missing energy blank',
      (tester) async {
    const service = RecipeNutritionService();
    final withEnergy = service.build(
      id: 'recipe-1',
      name: "Mum's Chicken Curry",
      servings: 2,
      ingredients: const [
        RecipeIngredient(
          foodId: 'chicken',
          foodName: 'Chicken',
          grams: 200,
          nutrientsPer100g: {NutrientCode.energyKcal: 165},
        ),
      ],
    );
    final withoutEnergy = service.build(
      id: 'recipe-2',
      name: 'Herb Mix',
      servings: 1,
      ingredients: const [
        RecipeIngredient(
          foodId: 'herbs',
          foodName: 'Herbs',
          grams: 10,
          nutrientsPer100g: {NutrientCode.proteinG: 2},
        ),
      ],
    );

    SharedPreferences.setMockInitialValues({
      'nutrivoya.recipes.v1': jsonEncode([
        withEnergy.toJson(),
        withoutEnergy.toJson(),
      ]),
    });
    final prefs = LocalPreferences(await SharedPreferences.getInstance());
    final container = ProviderContainer(
      overrides: [
        localPreferencesSyncProvider.overrideWithValue(prefs),
      ],
    );

    final router = GoRouter(
      initialLocation: '/recipes/recipe-1',
      routes: [
        GoRoute(
          path: '/recipes/:id',
          builder: (context, state) =>
              RecipeDetailsScreen(recipeId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/food/:id',
          builder: (context, state) => Scaffold(
            body: Text('opened ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Mum's Chicken Curry"), findsOneWidget);
    expect(find.textContaining('kcal per serving'), findsOneWidget);

    await tester.tap(find.text('Add to meal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('opened recipe:recipe-1'), findsOneWidget);

    router.go('/recipes/recipe-2');
    await tester.pumpAndSettle();
    expect(find.text('Nutrition data unavailable'), findsOneWidget);
    expect(find.textContaining('0 kcal'), findsNothing);
    container.dispose();
  });
}
