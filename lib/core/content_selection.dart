import 'dart:math';

T selectWithoutRepeat<T>(List<T> items, T? previous, Random random) {
  if (items.isEmpty) {
    throw ArgumentError.value(items, 'items', 'Must not be empty.');
  }
  final candidates = previous == null || items.length == 1
      ? items
      : items.where((item) => item != previous).toList();
  return candidates[random.nextInt(candidates.length)];
}

class SpyRound {
  const SpyRound(
      {required this.word, required this.category, required this.spy});

  final String word;
  final String category;
  final int spy;

  static SpyRound deal({
    required Map<String, List<String>> categories,
    required int playerCount,
    required Random random,
    String? previousWord,
  }) {
    if (playerCount < 3 || playerCount > 12 || categories.isEmpty) {
      throw ArgumentError('Spy requires 3 to 12 players and word categories.');
    }
    final entries = [
      for (final entry in categories.entries)
        for (final word in entry.value) (entry.key, word),
    ];
    final candidates = previousWord == null || entries.length == 1
        ? entries
        : entries.where((entry) => entry.$2 != previousWord).toList();
    final selected = candidates[random.nextInt(candidates.length)];
    return SpyRound(
      word: selected.$2,
      category: selected.$1,
      spy: random.nextInt(playerCount),
    );
  }
}

class ActItOutScore {
  int correct = 0;

  void markCorrect() => correct++;
  void skip() {}
}
