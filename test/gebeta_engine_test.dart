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
}
