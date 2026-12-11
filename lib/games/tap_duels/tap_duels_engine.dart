enum TapDuelMode { sprint, reaction, target }

class TapDuelState {
  TapDuelState({required this.playerCount, required this.mode})
      : scores = List<int>.filled(playerCount, 0) {
    if (playerCount < 2 || playerCount > 4) {
      throw ArgumentError.value(
          playerCount, 'playerCount', 'Use 2 to 4 players.');
    }
  }

  final int playerCount;
  final TapDuelMode mode;
  final List<int> scores;
  int? reactionWinner;
  int? targetPlayer;
  bool reactionActive = false;

  void startReaction() {
    if (mode != TapDuelMode.reaction) return;
    reactionWinner = null;
    reactionActive = true;
  }

  void setTarget(int player) {
    if (mode == TapDuelMode.target && player >= 0 && player < playerCount) {
      targetPlayer = player;
    }
  }

  void tap(int player) {
    if (player < 0 || player >= playerCount) return;
    switch (mode) {
      case TapDuelMode.sprint:
        scores[player]++;
      case TapDuelMode.reaction:
        if (reactionActive && reactionWinner == null) {
          reactionWinner = player;
          reactionActive = false;
          scores[player]++;
        }
      case TapDuelMode.target:
        if (player == targetPlayer) scores[player]++;
    }
  }
}
