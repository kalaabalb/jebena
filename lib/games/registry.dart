import '../core/jebena_game.dart';
import 'tap_duels/tap_duels_game.dart';
import 'fidel_duel/fidel_duel_game.dart';
import 'gebeta/gebeta_game.dart';
import 'act_it_out/act_it_out_game.dart';
import 'truth_or_dare/truth_or_dare_game.dart';
import 'proverbs/proverbs_game.dart';
import 'riddles/riddles_game.dart';
import 'spy/spy_game.dart';

/// Games available to the shell. Modules register here as they are added.
final List<JebenaGame> gameRegistry = [
  gebetaGame,
  spyGame,
  actItOutGame,
  proverbsGame,
  riddlesGame,
  tapDuelsGame,
  truthOrDareGame,
  fidelDuelGame,
];

enum PlayerTier {
  solo('Solo', 1, 1),
  pair('Pair', 2, 2),
  trio('Trio', 3, 3),
  quartet('Quartet', 4, 4),
  party('Party', 5, 12);

  const PlayerTier(this.label, this.minPlayers, this.maxPlayers);

  final String label;
  final int minPlayers;
  final int maxPlayers;

  bool includes(int count) => count >= minPlayers && count <= maxPlayers;

  String get localizationKey => switch (this) {
        PlayerTier.solo => 'tier.solo',
        PlayerTier.pair => 'tier.pair',
        PlayerTier.trio => 'tier.trio',
        PlayerTier.quartet => 'tier.quartet',
        PlayerTier.party => 'tier.party',
      };
}

List<JebenaGame> gamesForTier(PlayerTier tier) {
  return gameRegistry
      .where((game) =>
          game.minPlayers <= tier.maxPlayers &&
          game.maxPlayers >= tier.minPlayers)
      .toList()
    ..sort((a, b) => b.addedOn.compareTo(a.addedOn));
}

bool isNewGame(JebenaGame game, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return !game.addedOn.isAfter(today) &&
      today.difference(game.addedOn).inDays < 14;
}
