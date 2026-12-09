class GameSession {
  GameSession({
    required this.playerCount,
    this.playerNames = const [],
    this.teamOnePlayers = const [],
    this.teamTwoPlayers = const [],
    this.gameId,
    this.avatarIds = const [],
    this.roundNumber = 1,
    this.onScore,
    this.onComplete,
  });

  final int playerCount;
  final List<String> playerNames;
  final List<String> teamOnePlayers;
  final List<String> teamTwoPlayers;
  final List<int> avatarIds;
  final String? gameId;
  final int roundNumber;
  final void Function(String player, int points)? onScore;
  final void Function()? onComplete;

  void reportScore(String player, int points) => onScore?.call(player, points);

  void completeRound() => onComplete?.call();
}
