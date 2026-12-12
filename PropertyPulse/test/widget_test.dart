import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:propertypulse/browse.dart';
import 'package:propertypulse/data.dart';

void main() {
  testWidgets(
    'search form returns location, price, type and amenity together',
    (tester) async {
      SearchFilters? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await showDialog<SearchFilters>(
                    context: context,
                    builder: (_) => const FilterDialog(
                      filters: SearchFilters(
                        homeType: 'Single family',
                        amenity: 'Garage',
                      ),
                    ),
                  );
                },
                child: const Text('Filters'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '30060');
      await tester.enterText(fields.at(1), '325000');
      await tester.enterText(fields.at(2), '325000');
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      expect(selected?.data, {
        'location': '30060',
        'minPrice': 325000,
        'maxPrice': 325000,
        'homeType': 'Single family',
        'amenity': 'Garage',
      });
    },
  );

  test('empty-result recovery removes only the amenity first', () {
    const filters = SearchFilters(
      location: 'Marietta',
      maxPrice: 350000,
      homeType: 'Condo',
      amenity: 'Garage',
    );
    final updated = filters.loosen();
    expect(updated.amenity, '');
    expect(updated.homeType, 'Condo');
    expect(updated.location, 'Marietta');
    expect(updated.maxPrice, 350000);
  });
}
