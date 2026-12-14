import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/in_process_game_transport.dart';
import 'package:jebena/games/truth_or_dare/network_truth_or_dare_screen.dart';

void main() {
  testWidgets(
      'all phones see prompt, current player can choose, and scores stay zero',
      (tester) async {
    final (host, client) = InProcessGameTransport.pair();
    final scores = <String, int>{};
    var completed = false;
    final hostSession = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      transport: host,
      onScore: (player, points) => scores[player] = points,
      onComplete: () => completed = true,
    );
    final clientSnapshots = <Map<String, Object?>>[];
    final subscription = client.incoming.listen((message) {
      if (message.type == 'state_snapshot') {
        clientSnapshots
            .add(Map<String, Object?>.from(message.payload['state'] as Map));
      }
    });
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkTruthOrDareScreen(
        session: hostSession,
        prompts: const {
          'truth': ['Family truth prompt'],
          'dare': ['Family dare prompt'],
        },
      ),
    ));
    expect(find.text('Host\'s turn'), findsOneWidget);
    await tester.tap(find.text('Truth'));
    await tester.pump();
    expect(find.text('Family truth prompt'), findsOneWidget);
    expect(clientSnapshots.last['prompt'], 'Family truth prompt');

    await tester.tap(find.text('Next player'));
    await tester.pump();
    expect(find.text('Client\'s turn'), findsOneWidget);
    client.send(GameMessage(
      type: 'intent',
      seat: 1,
      payload: const {'action': 'choose', 'kind': 'dare'},
    ));
    await tester.pump();
    expect(find.text('Family dare prompt'), findsOneWidget);
    expect(clientSnapshots.last['kind'], 'dare');

    await tester.tap(find.text('Finish round'));
    await tester.pump();
    expect(completed, isTrue);
    expect(scores, {'Host': 0, 'Client': 0});
    unawaited(subscription.cancel());
    await tester.pumpWidget(const SizedBox.shrink());
    host.close();
    client.close();
  });
}
