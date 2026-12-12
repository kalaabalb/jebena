import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/in_process_game_transport.dart';
import 'package:jebena/core/net/net_game_transport.dart';
import 'package:jebena/games/gebeta/network_gebeta_screen.dart';

void main() {
  testWidgets('joiner sees own row at the bottom, oriented from their side',
      (tester) async {
    final (_, client) = InProcessGameTransport.pair();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkGebetaScreen(
        session: GameSession(
          playerCount: 2,
          playerNames: const ['Host', 'Client'],
          transport: client,
        ),
        initialSnapshot: {
          'game': 'gebeta',
          'pits': List<int>.filled(12, 4),
          'captured': const [0, 0],
          'currentPlayer': 1,
        },
      ),
    ));

    expect(
        tester.getTopLeft(find.byKey(const ValueKey('gebeta-row-0'))).dy,
        lessThan(
            tester.getTopLeft(find.byKey(const ValueKey('gebeta-row-1'))).dy));
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('gebeta-pit-5'))).dx,
        lessThan(
            tester.getTopLeft(find.byKey(const ValueKey('gebeta-pit-0'))).dx));
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('gebeta-pit-11'))).dx,
        lessThan(
            tester.getTopLeft(find.byKey(const ValueKey('gebeta-pit-6'))).dx));
    client.close();
  });

  testWidgets('a phone can tap only pits owned by its seat', (tester) async {
    final (host, client) = InProcessGameTransport.pair();
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'Client'],
      transport: client,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkGebetaScreen(
        session: session,
        initialSnapshot: {
          'game': 'gebeta',
          'players': const ['Host', 'Client'],
          'pits': List<int>.filled(12, 4),
          'captured': const [0, 0],
          'currentPlayer': 1,
        },
      ),
    ));

    expect(
        tester
            .widget<InkWell>(find.byKey(const ValueKey('gebeta-pit-6')))
            .onTap,
        isNotNull);
    expect(
        tester
            .widget<InkWell>(find.byKey(const ValueKey('gebeta-pit-0')))
            .onTap,
        isNull);
    final intent = host.incoming.first;
    await tester.tap(find.byKey(const ValueKey('gebeta-pit-6')));
    await tester.pump();
    expect((await intent).payload, {'action': 'move', 'pit': 6});
    client.close();
    host.close();
  });

  testWidgets(
      'host rejects out-of-turn and wrong-row intents, accepts legal move',
      (tester) async {
    late NetGameTransport host;
    late NetGameTransport client;
    await tester.runAsync(() async {
      host = await NetGameTransport.startHost(
        roomCode: '5831',
        address: InternetAddress.loopbackIPv4,
        maxClients: 1,
      );
      client = NetGameTransport.client(
        serverAddress: '127.0.0.1',
        serverPort: host.port!,
        roomCode: '5831',
        clientId: 'gebeta-client',
        playerName: 'ሚኪ',
      );
      await client.connect();
      host.lockJoins();
    });

    final hostSession = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'ሚኪ'],
      transport: host,
    );
    final clientSession = GameSession(
      playerCount: 2,
      playerNames: const ['Host', 'ሚኪ'],
      transport: client,
    );
    final receivedSnapshots = <Map<String, Object?>>[];
    final subscription = client.incoming.listen((message) {
      if (message.type == 'state_snapshot') {
        final state = Map<String, Object?>.from(
          message.payload['state'] as Map,
        );
        receivedSnapshots.add(state);
      }
    });
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: NetworkGebetaScreen(session: hostSession),
    ));
    await tester.runAsync(() async {
      hostSession.publishSnapshot({
        'game': 'gebeta',
        'players': const ['Host', 'ሚኪ'],
        'pits': List<int>.filled(12, 4),
        'captured': const [0, 0],
        'currentPlayer': 0,
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    expect(receivedSnapshots, isNotEmpty);
    expect(receivedSnapshots.last['game'], 'gebeta');
    receivedSnapshots.clear();

    clientSession.sendMessage(GameMessage(
      type: 'intent',
      payload: {'action': 'move', 'pit': 6},
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    expect(receivedSnapshots, isEmpty);

    await tester.tap(find.byKey(const ValueKey('gebeta-pit-0')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    expect(receivedSnapshots, hasLength(1));
    expect(receivedSnapshots.last['currentPlayer'], 1);

    clientSession.sendMessage(GameMessage(
      type: 'intent',
      payload: {'action': 'move', 'pit': 0},
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    expect(receivedSnapshots, hasLength(1));

    clientSession.sendMessage(GameMessage(
      type: 'intent',
      payload: {'action': 'move', 'pit': 6},
    ));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    expect(receivedSnapshots, hasLength(2));
    final snapshot = receivedSnapshots.last;
    expect(snapshot['game'], 'gebeta');
    expect(snapshot['pits'], hasLength(12));
    expect(snapshot['captured'], hasLength(2));
    expect(snapshot['currentPlayer'], 0);
    expect(snapshot['players'], ['Host', 'ሚኪ']);

    await tester.runAsync(() async {
      await subscription.cancel();
      client.close();
      host.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  });
}
