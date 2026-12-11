import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/in_process_game_transport.dart';

void main() {
  test('in-process pair delivers messages to the peer only', () async {
    final (sender, receiver) = InProcessGameTransport.pair();
    expect(sender.isHost, isTrue);
    expect(sender.seat, 0);
    expect(receiver.isHost, isFalse);
    expect(receiver.seat, 1);
    final nextMessage = receiver.incoming.first;
    final message = GameMessage(
      type: 'player_action',
      payload: {'seat': 2, 'action': 'tap'},
    );

    sender.send(message);

    expect(await nextMessage, message);
    sender.close();
    receiver.close();
  });

  test('messages round-trip through JSON without a socket', () {
    final original = GameMessage(
      type: 'score_reported',
      payload: {'player': 'ሀና', 'points': 5, 'round': 2},
      seat: 4,
      seq: 29,
    );
    final encoded = jsonEncode(original.toJson());
    final decoded = GameMessage.fromJson(
      Map<String, Object?>.from(jsonDecode(encoded) as Map),
    );

    expect(decoded, original);
  });

  test('GameSession reports scores and completion over its transport',
      () async {
    final transport = InProcessGameTransport();
    final messages = <GameMessage>[];
    final closed = Completer<void>();
    transport.incoming.listen(
      messages.add,
      onDone: closed.complete,
    );
    final callbacks = <String>[];
    final session = GameSession(
      playerCount: 1,
      roundNumber: 3,
      transport: transport,
      onScore: (player, points) => callbacks.add('$player:$points'),
      onComplete: () => callbacks.add('complete'),
    );

    session.reportScore('ሀና', 9);
    session.completeRound();
    await closed.future;

    expect(callbacks, ['ሀና:9', 'complete']);
    expect(messages, [
      GameMessage.scoreReported(player: 'ሀና', points: 9, roundNumber: 3),
      GameMessage.roundCompleted(roundNumber: 3),
    ]);
  });
}
