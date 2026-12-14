import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/in_process_game_transport.dart';
import 'package:jebena/core/net/net_game_transport.dart';
import 'package:jebena/core/team_split.dart';
import 'package:jebena/games/fidel_duel/models/question.dart';
import 'package:jebena/games/fidel_duel/network_fidel_duel_screen.dart';

List<QuestionData> _questions({int count = 6}) => [
      for (var index = 0; index < count; index++)
        QuestionData(
          word: 'clue $index',
          question: 'question text $index',
          answers: const ['Mango', 'Red Apple', 'Blue Berry', 'Pear'],
        ),
    ];

void main() {
  test('a network question set must contain at least six questions', () {
    expect(hasCompleteFidelNetworkSet(_questions(count: 5)), isFalse);
    expect(hasCompleteFidelNetworkSet(_questions()), isTrue);
  });

  test('answer normalization trims and collapses whitespace and case', () {
    expect(normalizeFidelAnswer('  Red   Apple  '), 'red apple');
  });

  test('no accepted answer earns no time bonus', () {
    expect(
      calculateNetworkFidelScore(answeredCount: 0, secondsLeft: 25),
      0,
    );
    expect(calculateNetworkFidelScore(answeredCount: 1, secondsLeft: 0), 1);
  });

  test('both teams must find every accepted answer to end early', () {
    const all = {'mango', 'pear'};
    expect(
      networkFidelQuestionComplete(
        acceptedAnswers: const ['Mango', 'Pear'],
        teamOneAnswers: all,
        teamTwoAnswers: all,
      ),
      isTrue,
    );
    expect(
      networkFidelQuestionComplete(
        acceptedAnswers: const ['Mango', 'Pear'],
        teamOneAnswers: all,
        teamTwoAnswers: const {'mango'},
      ),
      isFalse,
    );
  });

  testWidgets('clients get prompt but not accepted answers before reveal',
      (tester) async {
    final (hostTransport, clientTransport) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      teamOneSeats: const [0],
      teamTwoSeats: const [1],
      transport: clientTransport,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(
        session: session,
        questions: const [],
        initialSnapshot: const {
          'game': 'fidel_duel',
          'questionIndex': 0,
          'questionWord': 'clue 0',
          'questionText': 'question text 0',
          'secondsLeft': 30,
          'scores': [0, 0],
          'answerCounts': [0, 0],
          'phase': 'question',
        },
      ),
    ));

    expect(find.text('clue 0'), findsOneWidget);
    expect(find.text('question text 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('fidel-answer-field')), findsOneWidget);
    expect(find.text('Mango'), findsNothing);
    clientTransport.close();
    hostTransport.close();
  });

  testWidgets('typed answers validate privately and score once per team',
      (tester) async {
    late NetGameTransport host;
    late List<NetGameTransport> clients;
    await tester.runAsync(() async {
      host = await NetGameTransport.startHost(
        roomCode: '7319',
        hostName: 'Host',
        address: InternetAddress.loopbackIPv4,
        maxClients: 2,
      );
      clients = [
        for (var index = 0; index < 2; index++)
          NetGameTransport.client(
            serverAddress: '127.0.0.1',
            serverPort: host.port!,
            roomCode: '7319',
            clientId: 'typed-client-$index',
            playerName: 'Peer',
          ),
      ];
      for (final client in clients) {
        await client.connect();
      }
      host.lockJoins();
    });
    expect(host.peers.map((peer) => peer.name), ['Peer', 'Peer 2']);

    final clientSnapshots = [
      <Map<String, Object?>>[],
      <Map<String, Object?>>[]
    ];
    final clientFeedback = [<GameMessage>[], <GameMessage>[]];
    final subscriptions = <StreamSubscription<GameMessage>>[];
    for (var index = 0; index < clients.length; index++) {
      subscriptions.add(clients[index].incoming.listen((message) {
        if (message.type == 'state_snapshot') {
          clientSnapshots[index]
              .add(Map<String, Object?>.from(message.payload['state'] as Map));
        }
        if (message.type == 'answer_result') clientFeedback[index].add(message);
      }));
    }

    final names = ['Host', ...host.peers.map((peer) => peer.name)];
    final split = TeamSplit.fromAssignments(names, const [true, true, false]);
    final hostSession = GameSession(
      playerCount: names.length,
      playerNames: names,
      teamOnePlayers: split.teamOne,
      teamTwoPlayers: split.teamTwo,
      teamOneSeats: split.teamOneSeats,
      teamTwoSeats: split.teamTwoSeats,
      transport: host,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(
        session: hostSession,
        questions: _questions(),
      ),
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );

    expect(clientSnapshots[0], isNotEmpty);
    expect(clientSnapshots[0].last['questionWord'], 'clue 0');
    expect(clientSnapshots[0].last['questionText'], 'question text 0');
    expect(clientSnapshots[0].last.containsKey('acceptedAnswers'), isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('fidel-answer-field')),
      '  mAnGo  ',
    );
    await tester.tap(find.byKey(const ValueKey('fidel-add-answer')));
    await tester.pump();
    clients[0].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'text': 'incorrect'},
    ));
    clients[0].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'text': ' MANGO '},
    ));
    for (var count = 0; count < 10; count++) {
      clients[0].send(GameMessage(
        type: 'intent',
        payload: const {'action': 'answer', 'text': 'no match'},
      ));
    }
    clients[0].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'text': 'Red Apple'},
    ));
    final tooLong = List.filled(41, 'x').join();
    clients[1].send(GameMessage(
      type: 'intent',
      payload: {'action': 'answer', 'text': tooLong},
    ));
    clients[1].send(GameMessage(
      type: 'intent',
      payload: const {'action': 'answer', 'text': 'mango'},
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();

    expect(clientFeedback[0].first.payload['accepted'], isFalse);
    expect(clientFeedback[0][1].payload['accepted'], isTrue);
    expect(clientFeedback[0].last.payload['accepted'], isFalse);
    expect(clientFeedback[1].first.payload['accepted'], isFalse);
    expect(clientFeedback[1].last.payload['accepted'], isTrue);
    expect(clientSnapshots[0].last['answerCounts'], [1, 1]);
    expect(clientSnapshots[1].last.containsKey('acceptedAnswers'), isFalse);

    await tester.tap(find.byKey(const ValueKey('fidel-next')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    expect(clientSnapshots[0].last['phase'], 'reveal');
    expect(
        clientSnapshots[0].last['acceptedAnswers'], _questions().first.answers);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      for (final client in clients) {
        client.close();
      }
      host.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  });

  testWidgets('fake timer ends a question in reveal until host taps Next',
      (tester) async {
    final (host, client) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      teamOneSeats: const [0],
      teamTwoSeats: const [1],
      transport: host,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(session: session, questions: _questions()),
    ));

    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Accepted answers'), findsOneWidget);
    expect(find.text('Mango'), findsOneWidget);
    expect(find.text('Team 1: 0'), findsOneWidget);
    expect(find.text('Team 2: 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fidel-next')));
    await tester.pump();
    expect(find.text('Question 2 of 6'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    host.close();
    client.close();
  });

  testWidgets('question ends early once both teams find every answer',
      (tester) async {
    final (host, client) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      teamOneSeats: const [0],
      teamTwoSeats: const [1],
      transport: host,
    );
    final questions = _questions()
        .map((question) => QuestionData(
              word: question.word,
              question: question.question,
              answers: const ['Mango'],
            ))
        .toList();
    final clientMessages = <GameMessage>[];
    final subscription = client.incoming.listen(clientMessages.add);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(session: session, questions: questions),
    ));
    await tester.enterText(
        find.byKey(const ValueKey('fidel-answer-field')), 'mango');
    await tester.tap(find.byKey(const ValueKey('fidel-add-answer')));
    client.send(GameMessage(
      type: 'intent',
      seat: 1,
      payload: const {'action': 'answer', 'text': 'MANGO'},
    ));
    await tester.pump();

    expect(find.text('Accepted answers'), findsOneWidget);
    final latest = clientMessages
        .where((message) => message.type == 'state_snapshot')
        .last;
    final state = Map<String, Object?>.from(latest.payload['state'] as Map);
    expect(state['phase'], 'reveal');
    expect(state['scores'], [7, 7]);

    unawaited(subscription.cancel());
    await tester.pumpWidget(const SizedBox.shrink());
    host.close();
    client.close();
  });

  testWidgets('Next at 25 seconds gives unanswered teams no bonus',
      (tester) async {
    final (host, client) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      teamOneSeats: const [0],
      teamTwoSeats: const [1],
      transport: host,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkFidelDuelScreen(session: session, questions: _questions()),
    ));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Time left: 25s'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fidel-next')));
    await tester.pump();
    expect(find.text('Team 1: 0'), findsOneWidget);
    expect(find.text('Team 2: 0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    host.close();
    client.close();
  });
}
