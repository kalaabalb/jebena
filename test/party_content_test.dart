import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final game in ['spy', 'act_it_out']) {
    test('$game Amharic pack is Ethiopic without Arabic or Latin', () async {
      final amharic = await _load(game, 'am');
      final values = _contentStrings(amharic);
      final content = values.join(' ');
      expect(RegExp(r'[\u1200-\u137F]').hasMatch(content), isTrue);
      expect(
          RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]')
              .hasMatch(content),
          isFalse);
      expect(RegExp(r'[A-Za-z]').hasMatch(content), isFalse);
    });

    test('$game language packs have matching structures and counts', () async {
      final amharic = await _load(game, 'am');
      final english = await _load(game, 'en');
      if (game == 'spy') {
        final amCategories = amharic['categories'] as Map<String, dynamic>;
        final enCategories = english['categories'] as Map<String, dynamic>;
        expect(amCategories.keys, orderedEquals(enCategories.keys));
        expect(amharic['labels'].keys, orderedEquals(english['labels'].keys));
        for (final category in amCategories.keys) {
          final amWords = List<String>.from(amCategories[category] as List);
          final enWords = List<String>.from(enCategories[category] as List);
          expect(amWords, isNotEmpty, reason: category);
          expect(amWords, hasLength(enWords.length), reason: category);
          _expectUnique(amWords, '$category Amharic');
          _expectUnique(enWords, '$category English');
        }
      } else {
        final amWords = List<String>.from(amharic['words'] as List);
        final enWords = List<String>.from(english['words'] as List);
        expect(amWords, isNotEmpty);
        expect(amWords, hasLength(enWords.length));
        _expectUnique(amWords, 'Amharic');
        _expectUnique(enWords, 'English');
      }
    });
  }
}

Future<Map<String, dynamic>> _load(String game, String language) async =>
    jsonDecode(
            await rootBundle.loadString('assets/content/$game/$language.json'))
        as Map<String, dynamic>;

List<String> _contentStrings(Map<String, dynamic> json) {
  final values = <String>[];
  void collect(Object? value) {
    if (value is String) {
      values.add(value);
    } else if (value is Map) {
      for (final item in value.values) {
        collect(item);
      }
    } else if (value is Iterable) {
      for (final item in value) {
        collect(item);
      }
    }
  }

  collect(json);
  return values;
}

void _expectUnique(List<String> words, String label) {
  expect(words, everyElement(isNotEmpty), reason: label);
  expect(words.map((word) => word.trim().toLowerCase()).toSet(),
      hasLength(words.length),
      reason: '$label contains duplicates');
}
