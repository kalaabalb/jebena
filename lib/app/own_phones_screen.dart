import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/net/net_game_transport.dart';
import '../core/net/room_discovery.dart';
import '../core/game_session.dart';
import '../core/game_transport.dart';
import '../core/score_entry.dart';
import '../core/storage.dart';
import '../games/gebeta/network_gebeta_screen.dart';
import '../games/spy/network_spy_screen.dart';
import 'localization.dart';

class OwnPhonesScreen extends StatefulWidget {
  const OwnPhonesScreen({super.key});

  @override
  State<OwnPhonesScreen> createState() => _OwnPhonesScreenState();
}

class _OwnPhonesScreenState extends State<OwnPhonesScreen> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  final _addressController = TextEditingController();
  final _portController = TextEditingController();
  NetGameTransport? _transport;
  RoomDiscoveryHost? _discoveryHost;
  StreamSubscription<GameMessage>? _clientGameSubscription;
  Map<String, Object?>? _clientPublicState;
  Map<String, Object?>? _clientPrivateState;
  bool _enteredClientGame = false;
  String? _roomCode;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _addressController.dispose();
    _portController.dispose();
    unawaited(_clientGameSubscription?.cancel());
    _transport?.close();
    final discovery = _discoveryHost;
    if (discovery != null) unawaited(discovery.close());
    super.dispose();
  }

  Future<void> _host() async {
    final strings = AppStrings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    NetGameTransport? transport;
    RoomDiscoveryHost? discovery;
    try {
      final code = generateRoomCode();
      transport = await NetGameTransport.startHost(
        roomCode: code,
        maxClients: 11,
      );
      try {
        discovery = await RoomDiscoveryHost.start(
          roomCode: code,
          serverPort: transport.port!,
        );
      } catch (_) {
        _error = strings.text('network.discoveryUnavailable');
      }
      if (!mounted) {
        transport.close();
        if (discovery != null) await discovery.close();
        return;
      }
      setState(() {
        _transport = transport;
        _discoveryHost = discovery;
        _roomCode = code;
      });
    } catch (error) {
      transport?.close();
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final strings = AppStrings.of(context);
    final code = _codeController.text.trim();
    final typedAddress = _addressController.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(code)) {
      setState(() => _error = strings.text('network.invalidCode'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    NetGameTransport? transport;
    try {
      String address;
      int port;
      if (typedAddress.isNotEmpty) {
        address = typedAddress;
        final parsedPort = int.tryParse(_portController.text.trim());
        if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
          throw StateError(strings.text('network.invalidPort'));
        }
        port = parsedPort;
      } else {
        final found = await discoverRoom(code);
        if (found == null) {
          throw StateError(strings.text('network.noRoom'));
        }
        address = found.address;
        port = found.port;
      }
      const storage = JebenaStorage();
      final clientKey = 'network.clientId.$code';
      final clientId = await storage.readString(clientKey) ?? _newClientId();
      await storage.writeString(clientKey, clientId);
      transport = NetGameTransport.client(
        serverAddress: address,
        serverPort: port,
        roomCode: code,
        clientId: clientId,
        playerName: _nameController.text.trim().isEmpty
            ? strings.text('network.defaultName')
            : _nameController.text.trim(),
      );
      _clientGameSubscription = transport.incoming.listen(_onClientMessage);
      await transport.connect();
      if (!mounted) {
        transport.close();
        return;
      }
      setState(() => _transport = transport);
      _maybeEnterClientGame();
    } catch (error) {
      transport?.close();
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onClientMessage(GameMessage message) {
    if (message.type == 'state_snapshot') {
      final value = message.payload['state'];
      if (value is Map) {
        _clientPublicState = Map<String, Object?>.from(value);
        _maybeEnterClientGame();
      }
    } else if (message.type == 'private_state_snapshot') {
      final value = message.payload['state'];
      if (value is Map) {
        _clientPrivateState = Map<String, Object?>.from(value);
        _maybeEnterClientGame();
      }
    }
  }

  void _maybeEnterClientGame() {
    final publicState = _clientPublicState;
    final privateState = _clientPrivateState;
    final transport = _transport;
    final game = publicState?['game'];
    final spyReady = game == 'spy' &&
        publicState?['phase'] == 'private' &&
        privateState != null;
    final gebetaReady = game == 'gebeta';
    if (_enteredClientGame ||
        !mounted ||
        transport == null ||
        (!spyReady && !gebetaReady)) {
      return;
    }
    _enteredClientGame = true;
    final names =
        List<String>.from(publicState?['players'] as List? ?? const []);
    final session = GameSession(
      playerCount: names.length,
      playerNames: names,
      transport: transport,
      gameId: game as String,
    );
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => game == 'spy'
          ? NetworkSpyScreen(
              session: session,
              initialPublicState: publicState,
              initialPrivateState: privateState,
            )
          : NetworkGebetaScreen(
              session: session,
              initialSnapshot: publicState,
            ),
    ));
  }

  Future<void> _startNetworkSpy() async {
    final transport = _transport;
    if (transport == null || !transport.isHost) return;
    final strings = AppStrings.of(context);
    final peers = transport.peers;
    if (peers.length < 2 || peers.any((peer) => !peer.connected)) return;
    final players = [
      _nameController.text.trim().isEmpty
          ? strings.text('network.defaultName')
          : _nameController.text.trim(),
      ...peers.map((peer) => peer.name),
    ];
    if (players.length < 3) return;
    transport.lockJoins();
    final scores = <String, int>{};
    final session = GameSession(
      playerCount: players.length,
      playerNames: players,
      gameId: 'spy',
      transport: transport,
      onScore: (player, points) => scores[player] = points,
      onComplete: () => _finishNetworkGame('spy', scores),
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NetworkSpyScreen(session: session),
    ));
  }

  Future<void> _startNetworkGebeta() async {
    final transport = _transport;
    if (transport == null || !transport.isHost) return;
    final peers = transport.peers;
    if (peers.length != 1 || !peers.single.connected) return;
    final strings = AppStrings.of(context);
    final players = [
      _nameController.text.trim().isEmpty
          ? strings.text('network.defaultName')
          : _nameController.text.trim(),
      peers.single.name,
    ];
    transport.lockJoins();
    final scores = <String, int>{};
    final session = GameSession(
      playerCount: 2,
      playerNames: players,
      gameId: 'gebeta',
      transport: transport,
      onScore: (player, points) => scores[player] = points,
      onComplete: () => _finishNetworkGame('gebeta', scores),
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NetworkGebetaScreen(session: session),
    ));
  }

  Future<void> _finishNetworkGame(
      String gameId, Map<String, int> scores) async {
    const storage = JebenaStorage();
    final entries = await storage.readJsonList('scoreboard');
    entries.add(ScoreEntry(
      gameId: gameId,
      playedAt: DateTime.now(),
      scores: Map<String, int>.from(scores),
    ).toJson());
    if (entries.length > 100) entries.removeRange(0, entries.length - 100);
    await storage.writeJsonList('scoreboard', entries);
    final discovery = _discoveryHost;
    if (discovery != null) await discovery.close();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String _newClientId() {
    final random = Random.secure();
    return List<String>.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final transport = _transport;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('network.title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (transport == null) ...[
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: strings.text('network.playerName'),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _host,
                  icon: const Icon(Icons.wifi_tethering),
                  label: Text(strings.text('network.host')),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: strings.text('network.roomCode'),
                ),
              ),
              TextField(
                controller: _addressController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: strings.text('network.hostIp'),
                ),
              ),
              TextField(
                controller: _portController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: strings.text('network.hostPortOptional'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _join,
                  icon: const Icon(Icons.link),
                  label: Text(strings.text('network.join')),
                ),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ] else if (transport.isHost) ...[
              Center(
                child: Text(
                  strings.text('network.roomCodeValue', {'code': _roomCode!}),
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<String>>(
                future: localIpv4Addresses(),
                builder: (context, snapshot) {
                  final addresses = snapshot.data ?? const <String>[];
                  if (addresses.isEmpty) return const SizedBox.shrink();
                  return Text(
                    strings.text('network.hostAddress', {
                      'address': addresses.join(', '),
                      'port': transport.port!,
                    }),
                    textAlign: TextAlign.center,
                  );
                },
              ),
              const SizedBox(height: 20),
              Text(strings.text('network.lobby'),
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              _PeerList(
                transport: transport,
                hostName: _nameController.text.trim().isEmpty
                    ? strings.text('network.defaultName')
                    : _nameController.text.trim(),
                strings: strings,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 20),
              StreamBuilder<List<NetPeer>>(
                stream: transport.lobbyChanges,
                initialData: transport.peers,
                builder: (context, snapshot) {
                  final peers = snapshot.data ?? transport.peers;
                  final canStart = peers.length == 1 && peers.single.connected;
                  return SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: canStart ? _startNetworkGebeta : null,
                      child: Text(strings.text('network.startGebeta')),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<NetPeer>>(
                stream: transport.lobbyChanges,
                initialData: transport.peers,
                builder: (context, snapshot) {
                  final peers = snapshot.data ?? transport.peers;
                  final readyCount =
                      peers.where((peer) => peer.connected).length;
                  final allConnected = peers.every((peer) => peer.connected);
                  return SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: readyCount >= 2 && allConnected
                          ? _startNetworkSpy
                          : null,
                      child: Text(strings.text('network.startSpy')),
                    ),
                  );
                },
              ),
            ] else ...[
              Center(
                child: Text(
                  strings.text('network.joinedSeat', {'seat': transport.seat!}),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 12),
              Text(strings.text('network.waitHost'),
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              StreamBuilder<NetConnectionState>(
                stream: transport.connectionStates,
                builder: (context, snapshot) => Text(
                  strings.text(_connectionKey(snapshot.data?.status ??
                      transport.connectionState.status)),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _connectionKey(NetConnectionStatus status) => switch (status) {
        NetConnectionStatus.connected => 'network.connected',
        NetConnectionStatus.reconnecting => 'network.reconnecting',
        NetConnectionStatus.closed => 'network.closed',
      };
}

class _PeerList extends StatelessWidget {
  const _PeerList({
    required this.transport,
    required this.hostName,
    required this.strings,
  });

  final NetGameTransport transport;
  final String hostName;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<NetPeer>>(
        stream: transport.lobbyChanges,
        initialData: transport.peers,
        builder: (context, snapshot) {
          final peers = snapshot.data ?? const <NetPeer>[];
          return Column(
            children: [
              ListTile(
                leading: const CircleAvatar(child: Text('0')),
                title: Text(hostName),
                subtitle: Text(strings.text('network.hostSeat')),
                trailing: Icon(Icons.wifi,
                    color: Theme.of(context).colorScheme.secondary),
              ),
              if (peers.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(strings.text('network.noPhones')),
                ),
              for (final peer in peers)
                ListTile(
                  leading: CircleAvatar(child: Text('${peer.seat}')),
                  title: Text(peer.name),
                  subtitle:
                      Text(strings.text('network.seat', {'seat': peer.seat})),
                  trailing: Icon(
                    peer.connected ? Icons.wifi : Icons.wifi_off,
                    color: peer.connected
                        ? Theme.of(context).colorScheme.secondary
                        : Theme.of(context).disabledColor,
                  ),
                ),
            ],
          );
        },
      );
}
