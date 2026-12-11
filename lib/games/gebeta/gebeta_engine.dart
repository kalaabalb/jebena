import 'dart:math';

class GebetaState {
  GebetaState._({
    required this.pits,
    required this.captured,
    required this.currentPlayer,
    required this.isComplete,
  });

  factory GebetaState.initial() => GebetaState._(
        pits: List<int>.filled(12, 4),
        captured: [0, 0],
        currentPlayer: 0,
        isComplete: false,
      );

  factory GebetaState.fromPosition({
    required List<int> pits,
    List<int> captured = const [0, 0],
    int currentPlayer = 0,
  }) {
    if (pits.length != 12 ||
        captured.length != 2 ||
        pits.any((seeds) => seeds < 0) ||
        captured.any((seeds) => seeds < 0) ||
        currentPlayer < 0 ||
        currentPlayer > 1) {
      throw ArgumentError('Invalid Gebeta position.');
    }
    return GebetaState._(
      pits: List.of(pits),
      captured: List.of(captured),
      currentPlayer: currentPlayer,
      isComplete: _sideIsEmpty(pits, currentPlayer),
    );
  }

  final List<int> pits;
  final List<int> captured;
  final int currentPlayer;
  final bool isComplete;

  bool get currentPlayerHasMove =>
      _sideIndices(currentPlayer).any((index) => pits[index] > 0);

  int chooseComputerPit({Random? random}) {
    final rng = random ?? Random();
    final legal = _sideIndices(currentPlayer)
        .where((index) => pits[index] > 0)
        .toList();
    if (legal.isEmpty) throw StateError('The current player has no legal move.');
    var bestScore = 0;
    var bestPits = <int>[];
    for (final pit in legal) {
      final result = playPit(pit);
      final score = result.state.captured[currentPlayer] - captured[currentPlayer];
      if (score > bestScore) {
        bestScore = score;
        bestPits = [pit];
      } else if (score == bestScore && score > 0) {
        bestPits.add(pit);
      }
    }
    if (bestScore > 0) return bestPits[rng.nextInt(bestPits.length)];
    return legal[rng.nextInt(legal.length)];
  }

  GebetaMoveResult playPit(int pit) {
    if (isComplete ||
        pit < 0 ||
        pit >= 12 ||
        !_sideIndices(currentPlayer).contains(pit)) {
      throw ArgumentError.value(pit, 'pit', 'Choose one of your own pits.');
    }
    if (pits[pit] == 0) throw ArgumentError.value(pit, 'pit', 'Pit is empty.');

    final nextPits = List<int>.of(pits);
    final nextCaptured = List<int>.of(captured);
    var seeds = nextPits[pit];
    nextPits[pit] = 0;
    var lastPit = pit;
    var didCapture = false;
    final sowFrames = <GebetaState>[];
    final sowPath = <int>[];
    final seenRelayStates = <String>{};
    seenRelayStates.add('${nextPits.join(',')}|$seeds|$lastPit');
    var sownSeeds = 0;
    var moveCapped = false;

    while (seeds > 0 || nextPits[lastPit] > 0) {
      while (seeds > 0) {
        lastPit = (lastPit + 1) % 12;
        final wasEmpty = nextPits[lastPit] == 0;
        nextPits[lastPit]++;
        seeds--;
        sownSeeds++;
        if (sowFrames.length < 576) {
          sowPath.add(lastPit);
          sowFrames.add(
            GebetaState._(
              pits: List.of(nextPits),
              captured: List.of(nextCaptured),
              currentPlayer: currentPlayer,
              isComplete: false,
            ),
          );
        }
        if (sownSeeds >= 2000) {
          nextPits[lastPit] += seeds;
          seeds = 0;
          moveCapped = true;
          break;
        }
        if (seeds == 0 && wasEmpty) {
          if (_owns(currentPlayer, lastPit)) {
            final opposite = 11 - lastPit;
            if (nextPits[opposite] > 0) {
              nextCaptured[currentPlayer] +=
                  nextPits[lastPit] + nextPits[opposite];
              nextPits[lastPit] = 0;
              nextPits[opposite] = 0;
              didCapture = true;
            }
          }
          break;
        }
        if (seeds == 0) {
          seeds = nextPits[lastPit];
          nextPits[lastPit] = 0;
          final relayState = '${nextPits.join(',')}|$seeds|$lastPit';
          if (!seenRelayStates.add(relayState)) {
            nextPits[lastPit] += seeds;
            seeds = 0;
            break;
          }
        }
      }
      if (seeds == 0 || moveCapped) break;
    }

    var nextPlayer = 1 - currentPlayer;
    var complete = _sideIsEmpty(nextPits, nextPlayer);
    if (complete) {
      for (final index in _sideIndices(currentPlayer)) {
        nextCaptured[currentPlayer] += nextPits[index];
        nextPits[index] = 0;
      }
    }
    final state = GebetaState._(
      pits: nextPits,
      captured: nextCaptured,
      currentPlayer: nextPlayer,
      isComplete: complete,
    );
    return GebetaMoveResult(
      state: state,
      captured: didCapture,
      sowFrames: sowFrames,
      sowPath: sowPath,
    );
  }

  static bool _sideIsEmpty(List<int> pits, int player) =>
      _sideIndices(player).every((index) => pits[index] == 0);

  static List<int> _sideIndices(int player) => player == 0
      ? List.generate(6, (index) => index)
      : List.generate(6, (index) => index + 6);

  static bool _owns(int player, int pit) => player == 0 ? pit < 6 : pit >= 6;
}

class GebetaMoveResult {
  const GebetaMoveResult({
    required this.state,
    required this.captured,
    required this.sowFrames,
    required this.sowPath,
  });

  final GebetaState state;
  final bool captured;
  final List<GebetaState> sowFrames;
  final List<int> sowPath;
}
