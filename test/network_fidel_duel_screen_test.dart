import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/in_process_game_transport.dart';
import 'package:jebena/core/net/net_game_transport.dart';
import 'package:jebena/games/fidel_duel/models/question.dart';
import 'package:jebena/games/fidel_duel/network_fidel_duel_screen.dart';

List<QuestionData> _questions() => [
      for (var index = 0; index < 6; index++)
        QuestionData(
          word: 'clue $index',
          question: 'question text $index',
          answers: ['answer 0', 'answer 1', 'answer 2', 'answer 3', 'extra'],
        ),
    ];

void main() {
  testWidgets('client gets choices without the question text', (tester) async {
    final (hostTransport, transport) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      teamOnePlayers: const ['Host'],
      teamTwoPlayers: const ['Client'],
      transport: transport,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(
        session: session,
        questions: const [],
        initialSnapshot: const {
          'game': 'fidel_duel',
          'players': ['Host', 'Client'],
          'teamOnePlayers': ['Host'],
          'teamTwoPlayers': ['Client'],
          'questionIndex': 0,
          'secondsLeft': 30,
          'scores': [0, 0],
          'phase': 'question',
          'options': ['answer 0', 'answer 1', 'answer 2', 'answer 3'],
          'answeredSeats': [],
        },
      ),
    ));

    expect(find.text('answer 0'), findsOneWidget);
    expect(find.text('question text 0'), findsNothing);
    transport.close();
    hostTransport.close();
  });

  testWidgets('host accepts one answer per phone and scores both teams',
      (tester) async {
    late NetGameTransport host;
    late List<NetGameTransport> clients;
    await tester.runAsync(() async {
      host = await NetGameTransport.startHost(
        roomCode: '7319',
        address: InternetAddress.loopbackIPv4,
        maxClients: 3,
      );
      clients = [
        for (var index = 0; index < 3; index++)
          NetGameTransport.client(
            serverAddress: '127.0.0.1',
            serverPort: host.port!,
            roomCode: '7319',
            clientId: 'fidel-client-$index',
            playerName: 'Client $index',
          ),
      ];
      for (final client in clients) {
        await client.connect();
      }
      host.lockJoins();
    });
    const names = ['Host', 'Client 0', 'Client 1', 'Client 2'];
    final session = GameSession(
      playerCount: 4,
      playerNames: names,
      teamOnePlayers: const ['Host', 'Client 1'],
      teamTwoPlayers: const ['Client 0', 'Client 2'],
      transport: host,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(session: session, questions: _questions()),
    ));

    await tester.tap(find.byKey(const ValueKey('fidel-answer-0')));
    clients[0].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'choice': 1},
    ));
    clients[0].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'choice': 2},
    ));
    clients[1].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'choice': 0},
    ));
    clients[2].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'choice': 2},
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();

    expect(find.text('Question 2 of 6'), findsOneWidget);
    expect(find.text('Team 1: 7'), findsOneWidget);
    expect(find.text('Team 2: 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      for (final client in clients) {
        client.close();
      }
      host.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  });
}
