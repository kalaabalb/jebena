import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/app/localization.dart';

void main() {
  test('round names are localized in Amharic and English', () {
    const expected = {
      'round.1': ['Abol', 'አቦል'],
      'round.2': ['Tona', 'ቶና'],
      'round.3': ['Baraka', 'በረካ'],
    };
    for (final entry in expected.entries) {
      expect(AppStrings.forLocale(const Locale('en')).text(entry.key),
          entry.value[0]);
      expect(AppStrings.forLocale(const Locale('am')).text(entry.key),
          entry.value[1]);
    }
  });
}
