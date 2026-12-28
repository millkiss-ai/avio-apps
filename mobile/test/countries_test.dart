import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/screens/onboarding_screen.dart';
import 'package:pulse/utils/countries.dart';
import 'package:pulse/widgets/country_picker_sheet.dart';

void main() {
  group('worldwide country catalogue', () {
    test('contains all 195 countries with unique codes and names', () {
      expect(allCountries, hasLength(195));
      expect(allCountries.map((c) => c.code).toSet(), hasLength(195));
      expect(allCountries.map((c) => c.name).toSet(), hasLength(195));
      expect(countryContinents, [
        'Africa',
        'Asia',
        'Europe',
        'North America',
        'South America',
        'Oceania',
      ]);
      for (final country in allCountries) {
        expect(countryContinents, contains(country.continent), reason: country.name);
        expect(country.code, matches(RegExp(r'^[A-Z]{2}$')));
      }
    });

    test('groups every country across all six continents', () {
      final counts = <String, int>{};
      for (final continent in countryContinents) {
        counts[continent] = countriesInContinent(continent).length;
      }
      expect(counts, {
        'Africa': 54,
        'Asia': 48,
        'Europe': 44,
        'North America': 23,
        'South America': 12,
        'Oceania': 14,
      });
    });

    test('finds countries beyond the original launch list by code or name', () {
      expect(countryByCode('jp')?.name, 'Japan');
      expect(countryByCode('br')?.continent, 'South America');
      expect(countryByCode('fj')?.continent, 'Oceania');
      expect(countryByName('japan')?.code, 'JP');
      expect(countryByName('Vatican City')?.continent, 'Europe');
      expect(countryByName('palestine')?.continent, 'Asia');
      expect(countryByCode('XX'), isNull);
      expect(countryByName('Atlantis'), isNull);
    });

    test('groups server country maps by continent in canonical order', () {
      final groups = groupCountriesByContinent([
        {'code': 'FJ', 'name': 'Fiji'},
        {'code': 'US', 'name': 'United States', 'continent': 'North America'},
        {'code': 'JP', 'name': 'Japan', 'continent': 'Asia'},
        {'code': 'BR', 'name': 'Brazil'},
        {'code': 'GB', 'name': 'United Kingdom', 'continent': 'Europe'},
        {'code': 'NG', 'name': 'Nigeria', 'continent': 'Africa'},
        {'code': 'AU', 'name': 'Australia', 'continent': 'Oceania'},
        {'code': '', 'name': ''},
      ]);
      expect(groups.map((g) => g['name']).toList(), [
        'Africa',
        'Asia',
        'Europe',
        'North America',
        'South America',
        'Oceania',
      ]);
      // Missing continent is inferred from the local worldwide catalogue.
      final oceania = (groups.firstWhere((g) => g['name'] == 'Oceania')['countries'] as List)
          .cast<Map<String, dynamic>>();
      expect(oceania.map((c) => c['code']), containsAll(['FJ', 'AU']));
      expect(oceania.firstWhere((c) => c['code'] == 'FJ'), containsPair('continent', 'Oceania'));
      expect(
        (groups.firstWhere((g) => g['name'] == 'South America')['countries'] as List).single,
        containsPair('code', 'BR'),
      );
    });
  });

  group('CountryPickerSheet', () {
    testWidgets('shows worldwide summary and filters by country, code or continent', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CountryPickerSheet())),
      );
      await tester.pump();

      expect(find.text('Select country'), findsOneWidget);
      expect(find.textContaining('195 countries \u2022 6 continents \u2022 worldwide'), findsOneWidget);
      expect(find.text('Africa'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('country-search')), 'japan');
      await tester.pump();
      expect(find.byKey(const ValueKey('country-option-JP')), findsOneWidget);
      expect(find.text('Japan'), findsOneWidget);
      expect(find.byKey(const ValueKey('country-option-NG')), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('country-search')), 'jp');
      await tester.pump();
      expect(find.byKey(const ValueKey('country-option-JP')), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('country-search')), 'oceania');
      await tester.pump();
      expect(find.byKey(const ValueKey('country-option-FJ')), findsOneWidget);
      expect(find.text('Fiji'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('country-search')), 'zzz');
      await tester.pump();
      expect(find.textContaining('No countries match'), findsOneWidget);
    });
  });

  group('RegistrationScreen country field', () {
    testWidgets('lets a new account choose any country worldwide and groups by continent',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: RegistrationScreen()));
      await tester.pump();

      expect(find.text('United States'), findsOneWidget);
      expect(find.textContaining('North America \u2022 US'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('signup-country')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('country-picker-title')), findsOneWidget);
      expect(find.textContaining('195 countries \u2022 6 continents \u2022 worldwide'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('country-search')), 'japan');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('country-option-JP')));
      await tester.pumpAndSettle();

      expect(find.text('Japan'), findsOneWidget);
      expect(find.textContaining('Asia \u2022 JP'), findsOneWidget);
      expect(find.text('United States'), findsNothing);
      expect(find.byKey(const ValueKey('country-picker-title')), findsNothing);
    });
  });
}
