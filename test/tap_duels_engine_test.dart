import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/games/tap_duels/tap_duels_engine.dart';

void main() {
  test('Tap Sprint counts each player tap', () {
    final game = TapDuelState(playerCount: 3, mode: TapDuelMode.sprint);
    game.tap(0);
    game.tap(0);
    game.tap(2);
    expect(game.scores, [2, 0, 1]);
  });

  test('Quick Reaction awards only the first tap after GO', () {
    final game = TapDuelState(playerCount: 4, mode: TapDuelMode.reaction);
    game.tap(2);
    expect(game.scores, [0, 0, 0, 0]);
    game.startReaction();
    game.tap(2);
    game.tap(1);
    expect(game.scores, [0, 0, 1, 0]);
    expect(game.reactionWinner, 2);
  });

  test('Saffron Target scores only the player shown as target', () {
    final game = TapDuelState(playerCount: 2, mode: TapDuelMode.target);
    game.setTarget(1);
    game.tap(0);
    game.tap(1);
    expect(game.scores, [0, 1]);
  });
}
