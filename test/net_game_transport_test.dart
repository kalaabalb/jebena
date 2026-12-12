import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_transport.dart';
import 'package:jebena/core/net/net_game_transport.dart';
import 'package:jebena/core/team_split.dart';

void main() {
  group('NetGameTransport loopback', () {
    test('joins, sends intents and receives authoritative snapshots', () async {
      final host = await _host();
      final client = _client(host, 'client-one');
      final intent = host.incoming.first;
      final firstSnapshot = client.incoming.first;
      host.publishSnapshot({'round': 1, 'phase': 'lobby'});
      await client.connect();

      expect(client.seat, 1);
      expect((await firstSnapshot).payload['state'], {
        'round': 1,
        'phase': 'lobby',
      });

      final action = GameMessage(
        type: 'tap',
        payload: {'pit': 3},
      );
      client.send(action);
      final receivedIntent = await intent.timeout(const Duration(seconds: 2));
      expect(receivedIntent.type, 'intent');
      expect(receivedIntent.payload, {'event': action.toJson()});
      expect(receivedIntent.seat, 1);
      expect(receivedIntent.seq, 1);

      final nextSnapshot = client.incoming.first;
      host.publishSnapshot({'round': 2, 'phase': 'vote'});
      expect((await nextSnapshot).payload['state'], {
        'round': 2,
        'phase': 'vote',
      });

      client.close();
      host.close();
    });

    test('drop and rejoin keeps the seat and gets the latest snapshot',
        () async {
      final host = await _host();
      final client = _client(host, 'stable-client');
      await client.connect();
      expect(client.seat, 1);

      final disconnectedPeer = host.lobbyChanges.firstWhere(
        (peers) => peers.any((peer) => peer.seat == 1 && !peer.connected),
      );
      final rejoinedSnapshot = client.incoming.firstWhere(
        (message) =>
            message.type == 'state_snapshot' &&
            message.payload['state'] is Map &&
            (message.payload['state'] as Map)['version'] == 2,
      );
      final connectedAgain = client.connectionStates.firstWhere(
        (state) => state.status == NetConnectionStatus.connected,
      );
      final reconnecting = client.connectionStates.firstWhere(
        (state) => state.status == NetConnectionStatus.reconnecting,
      );

      await client.disconnect();
      expect((await reconnecting).status, NetConnectionStatus.reconnecting);
      expect(
        () => client.send(GameMessage(type: 'during_reconnect')),
        returnsNormally,
      );
      await disconnectedPeer.timeout(const Duration(seconds: 2));
      host.publishSnapshot({'version': 2});
      await connectedAgain.timeout(const Duration(seconds: 5));

      expect(client.seat, 1);
      expect((await rejoinedSnapshot).payload['state'], {'version': 2});
      expect(host.peers.single.seat, 1);
      expect(host.peers.single.connected, isTrue);

      client.close();
      host.close();
    });

    test('restarted client can begin its sequence again at one', () async {
      final host = await _host();
      final firstTransport = _client(host, 'restarted-client');
      await firstTransport.connect();
      for (var sequence = 1; sequence <= 5; sequence++) {
        final incoming = host.incoming.first;
        firstTransport.send(GameMessage(
          type: 'intent',
          payload: {'step': sequence},
        ));
        expect(
            (await incoming.timeout(const Duration(seconds: 2))).seq, sequence);
      }

      final disconnected = host.lobbyChanges.firstWhere(
        (peers) => peers.any((peer) => peer.seat == 1 && !peer.connected),
      );
      firstTransport.close();
      await disconnected.timeout(const Duration(seconds: 2));

      final restartedTransport = _client(host, 'restarted-client');
      await restartedTransport.connect();
      final restartedIntent = host.incoming.first;
      restartedTransport.send(GameMessage(
        type: 'intent',
        payload: {'step': 'after_restart'},
      ));

      final received =
          await restartedIntent.timeout(const Duration(seconds: 2));
      expect(received.seat, 1);
      expect(received.seq, 1);
      expect(received.payload, {'step': 'after_restart'});

      restartedTransport.close();
      host.close();
    });

    test('locked room rejects new clients but lets known clients rejoin',
        () async {
      final host = await _host();
      final original = _client(host, 'known-client');
      await original.connect();
      expect(original.seat, 1);
      final disconnected = host.lobbyChanges.firstWhere(
        (peers) => peers.any((peer) => peer.seat == 1 && !peer.connected),
      );
      original.close();
      await disconnected.timeout(const Duration(seconds: 2));
      host.lockJoins();

      final unknown = _client(host, 'new-client');
      await expectLater(
        unknown.connect(),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('game_started'),
        )),
      );
      unknown.close();

      final knownAgain = _client(host, 'known-client');
      await knownAgain.connect();
      expect(knownAgain.seat, 1);

      knownAgain.close();
      host.close();
    });

    test('closes a WebSocket that does not join before the handshake timeout',
        () async {
      final host = await _host(joinTimeout: const Duration(milliseconds: 60));
      final socket = await _rawSocket(host);
      final closed = _socketClosed(socket);

      await closed.timeout(const Duration(seconds: 2));

      expect(socket.closeCode, WebSocketStatus.policyViolation);
      socket.close();
      host.close();
    });

    test('closes a WebSocket that sends a frame larger than 16 KB', () async {
      final host = await _host();
      final socket = await _rawSocket(host);
      final closed = _socketClosed(socket);

      socket.add('x' * (16 * 1024 + 1));
      await closed.timeout(const Duration(seconds: 2));

      expect(socket.closeCode, WebSocketStatus.messageTooBig);
      socket.close();
      host.close();
    });

    test('host closure is observable and later sends do not throw', () async {
      final host = await _host();
      final client = _client(host, 'closing-client');
      await client.connect();
      final closed = client.connectionStates.firstWhere(
        (state) => state.status == NetConnectionStatus.closed,
      );

      host.close();
      expect((await closed).status, NetConnectionStatus.closed);
      expect(
          () => client.send(GameMessage(type: 'late_intent')), returnsNormally);
      expect(() => host.send(GameMessage(type: 'late_broadcast')),
          returnsNormally);
      client.close();
    });

    test('accepts twelve clients with distinct seats', () async {
      final host = await _host(maxClients: 12);
      final clients = [
        for (var i = 0; i < 12; i++) _client(host, 'client-$i'),
      ];

      await Future.wait(clients.map((client) => client.connect()));

      expect(clients.map((client) => client.seat).toSet(),
          Set<int>.from(List<int>.generate(12, (index) => index + 1)));
      expect(host.peers, hasLength(12));
      for (final client in clients) {
        client.close();
      }
      host.close();
    });

    test('duplicate lobby names get unique labels and teams retain seat ids',
        () async {
      final host = await NetGameTransport.startHost(
        roomCode: '2468',
        hostName: 'Host',
        address: InternetAddress.loopbackIPv4,
        maxClients: 2,
      );
      final first = NetGameTransport.client(
        serverAddress: '127.0.0.1',
        serverPort: host.port!,
        roomCode: '2468',
        clientId: 'same-name-one',
        playerName: 'Same name',
      );
      final second = NetGameTransport.client(
        serverAddress: '127.0.0.1',
        serverPort: host.port!,
        roomCode: '2468',
        clientId: 'same-name-two',
        playerName: 'Same name',
      );
      await first.connect();
      await second.connect();

      expect(first.seat, 1);
      expect(second.seat, 2);
      expect(host.peers.map((peer) => peer.name), ['Same name', 'Same name 2']);
      final split = TeamSplit.fromAssignments(
        [host.hostName, ...host.peers.map((peer) => peer.name)],
        const [true, false, false],
      );
      expect(split.teamOneSeats, [0]);
      expect(split.teamTwoSeats, [1, 2]);

      first.close();
      second.close();
      host.close();
    });

    test('private snapshots reach only their assigned phone', () async {
      final host = await _host();
      host.publishSnapshot(
        {'phase': 'private'},
        privateBySeat: {
          1: {'word': 'ዳቦ'},
          2: {'isSpy': true},
        },
      );
      final first = _client(host, 'private-one');
      final second = _client(host, 'private-two');
      final firstPrivate = first.incoming.firstWhere(
        (message) => message.type == 'private_state_snapshot',
      );
      final secondPrivate = second.incoming.firstWhere(
        (message) => message.type == 'private_state_snapshot',
      );
      await Future.wait([first.connect(), second.connect()]);

      expect((await firstPrivate).payload['state'], {'word': 'ዳቦ'});
      expect((await secondPrivate).payload['state'], {'isSpy': true});

      first.close();
      second.close();
      host.close();
    });
  });
}

Future<NetGameTransport> _host({
  int maxClients = 12,
  Duration joinTimeout = const Duration(seconds: 5),
}) =>
    NetGameTransport.startHost(
      roomCode: '2468',
      address: InternetAddress.loopbackIPv4,
      maxClients: maxClients,
      joinTimeout: joinTimeout,
    );

NetGameTransport _client(NetGameTransport host, String id) =>
    NetGameTransport.client(
      serverAddress: '127.0.0.1',
      serverPort: host.port!,
      roomCode: '2468',
      clientId: id,
      playerName: id,
    );

Future<WebSocket> _rawSocket(NetGameTransport host) => WebSocket.connect(
      'ws://127.0.0.1:${host.port}/game',
    );

Future<void> _socketClosed(WebSocket socket) {
  final done = Completer<void>();
  socket.listen(
    (_) {},
    onDone: () {
      if (!done.isCompleted) done.complete();
    },
    onError: (Object error) {
      if (!done.isCompleted) done.complete();
    },
    cancelOnError: true,
  );
  return done.future;
}
