import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/content_selection.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Spy deals exactly one spy and avoids the previous word', () {
    final words = {
      'animals': ['cat', 'horse'],
    };
    final round = SpyRound.deal(
      categories: words,
      playerCount: 8,
      random: Random(9),
      previousWord: 'cat',
    );
    expect(round.word, 'horse');
    expect(round.spy, inInclusiveRange(0, 7));
    final roles = List<bool>.generate(8, (index) => index == round.spy);
    expect(roles.where((isSpy) => isSpy), hasLength(1));
  });

  test('Act It Out counts correct words and does not score skips', () {
    final score = ActItOutScore();
    score.skip();
    score.markCorrect();
    score.skip();
    expect(score.correct, 1);
  });

  for (final game in ['proverbs', 'riddles']) {
    test('$game sample content can be selected without an immediate repeat',
        () async {
      final source =
          await rootBundle.loadString('assets/content/$game/am.json');
      final json = jsonDecode(source) as Map<String, dynamic>;
      expect(json['sample'], isTrue);
      final items = (json['items'] as List).cast<Map<String, dynamic>>();
      expect(items, isNotEmpty);
      final random = Random(4);
      final first = selectWithoutRepeat(items, null, random);
      if (items.length > 1) {
        final second = selectWithoutRepeat(items, first, random);
        expect(second, isNot(same(first)));
      }
    });
  }
}
