import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/games/gebeta/gebeta_engine.dart';

void main() {
  test('sows around the row and relay-sows an occupied final pit', () {
    final state = GebetaState.fromPosition(
      pits: [1, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0],
    );

    final result = state.playPit(0);

    expect(result.state.pits[0], 0);
    expect(result.state.pits[1], 0);
    expect(result.state.pits[2], 1);
    expect(result.state.pits[3], 1);
    expect(result.state.currentPlayer, 1);
    expect(result.captured, isFalse);
    expect(result.sowPath, [1, 2, 3]);
    expect(result.sowFrames.map((frame) => frame.pits), hasLength(3));
  });

  test('captures the last seed and the seeds opposite an empty own pit', () {
    final state = GebetaState.fromPosition(
      pits: [0, 1, 0, 0, 0, 0, 1, 0, 0, 3, 0, 0],
    );

    final result = state.playPit(1);

    expect(result.captured, isTrue);
    expect(result.state.captured[0], 4);
    expect(result.state.pits[2], 0);
    expect(result.state.pits[9], 0);
  });

  test('rejects a move from the other row or an empty pit', () {
    final state = GebetaState.initial();
    expect(() => state.playPit(6), throwsArgumentError);
    expect(
      () => state.playPit(0).state.playPit(0),
      throwsArgumentError,
    );
  });

  test('a relay capped at 2,000 seeds keeps all 24 seeds and passes turn', () {
    final state = GebetaState.fromPosition(
      pits: [1, 0, 1, 0, 2, 1, 0, 1, 0, 1, 2, 0],
      captured: [15, 0],
      currentPlayer: 1,
    );

    final result = state.playPit(10);

    expect(result.state.currentPlayer, 0);
    expect(_seedTotal(result.state), 24);
    expect(result.captured, isFalse);
    expect(result.sowPath.length, lessThanOrEqualTo(2000));
  });

  test('2,000 random full games terminate and conserve all 48 seeds', () {
    final random = Random(713);
    for (var game = 0; game < 2000; game++) {
      var state = GebetaState.initial();
      var moves = 0;
      while (!state.isComplete && moves < 50000) {
        final player = state.currentPlayer;
        final firstPit = player == 0 ? 0 : 6;
        final legal = [
          for (var pit = firstPit; pit < firstPit + 6; pit++)
            if (state.pits[pit] > 0) pit,
        ];
        expect(legal, isNotEmpty, reason: 'game $game move $moves');
        state = state.playPit(legal[random.nextInt(legal.length)]).state;
        moves++;
        expect(_seedTotal(state), 48, reason: 'game $game move $moves');
      }
      expect(state.isComplete, isTrue, reason: 'game $game exceeded move limit');
    }
  });

  test('the player with seeds remaining takes their row when play ends', () {
    final state = GebetaState.fromPosition(
      pits: [1, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      captured: [23, 22],
    );

    final result = state.playPit(0).state;

    expect(result.isComplete, isTrue);
    expect(result.pits, everyElement(0));
    expect(result.captured, [26, 22]);
    expect(_seedTotal(result), 48);
  });

  test('equal captured seed counts are a draw', () {
    final state = GebetaState.fromPosition(
      pits: [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      captured: [23, 24],
    );

    final result = state.playPit(0).state;

    expect(result.isComplete, isTrue);
    expect(result.captured, [24, 24]);
    expect(result.captured[0], result.captured[1]);
    expect(_seedTotal(result), 48);
  });

  test('computer chooses its largest capture or a random legal move', () {
    final capturePosition = GebetaState.fromPosition(
      pits: [0, 1, 0, 0, 1, 0, 0, 0, 0, 3, 0, 0],
    );
    expect(capturePosition.chooseComputerPit(random: Random(1)), 1);

    final noCapturePosition = GebetaState.fromPosition(
      pits: [1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0],
    );
    expect([0, 3], contains(noCapturePosition.chooseComputerPit(random: Random(2))));
  });
}

int _seedTotal(GebetaState state) =>
    state.pits.fold(0, (sum, seeds) => sum + seeds) +
    state.captured.fold(0, (sum, seeds) => sum + seeds);
