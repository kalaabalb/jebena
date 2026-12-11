import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/net/net_game_transport.dart';
import 'package:jebena/games/spy/network_spy_screen.dart';

void main() {
  testWidgets('own phone shows private state and submits a vote to host',
      (tester) async {
    late NetGameTransport host;
    late NetGameTransport client;
    await tester.runAsync(() async {
      host = await NetGameTransport.startHost(
        roomCode: '1729',
        address: InternetAddress.loopbackIPv4,
        maxClients: 2,
      );
      client = NetGameTransport.client(
        serverAddress: '127.0.0.1',
        serverPort: host.port!,
        roomCode: '1729',
        clientId: 'spy-client',
        playerName: 'Player 2',
      );
      await client.connect();
    });

    final session = GameSession(
      playerCount: 3,
      playerNames: const ['Host', 'Player 2', 'Player 3'],
      transport: client,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkSpyScreen(
        session: session,
        initialPublicState: const {
          'phase': 'private',
          'players': ['Host', 'Player 2', 'Player 3'],
          'category': 'Foods',
        },
        initialPrivateState: const {
          'isSpy': false,
          'word': 'injera',
          'category': 'Foods',
        },
      ),
    ));

    await tester.tap(find.text('Reveal privately'));
    await tester.pump();
    expect(find.textContaining('injera'), findsOneWidget);

    await tester.runAsync(() async {
      host.publishSnapshot({
        'phase': 'vote',
        'players': ['Host', 'Player 2', 'Player 3'],
        'voteCount': 0,
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    final nextIntent = host.incoming.first;
    await tester.tap(find.text('Host'));
    await tester.pump();
    await tester.tap(find.text('Submit vote'));
    await tester.pump();

    final vote = await tester
        .runAsync(() => nextIntent.timeout(const Duration(seconds: 2)));
    expect(vote, isNotNull);
    expect(vote!.seat, 1);
    expect(vote.payload, {'action': 'spy_vote', 'targetSeat': 0});

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      client.close();
      host.close();
    });
  });
}
