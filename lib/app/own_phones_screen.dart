import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/net/net_game_transport.dart';
import '../core/net/room_discovery.dart';
import '../core/game_session.dart';
import '../core/game_transport.dart';
import '../core/score_entry.dart';
import '../core/storage.dart';
import '../core/team_split.dart';
import '../games/fidel_duel/models/game_set.dart';
import '../games/fidel_duel/network_fidel_duel_screen.dart';
import '../games/fidel_duel/services/data_service.dart';
import '../games/gebeta/network_gebeta_screen.dart';
import '../games/spy/network_spy_screen.dart';
import '../games/truth_or_dare/content_pack.dart';
import '../games/truth_or_dare/network_truth_or_dare_screen.dart';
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
      final hostName = _nameController.text.trim().isEmpty
          ? strings.text('network.defaultName')
          : _nameController.text.trim();
      transport = await NetGameTransport.startHost(
        roomCode: code,
        hostName: hostName,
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
    final fidelReady = game == 'fidel_duel';
    final truthDareReady = game == 'truth_or_dare';
    if (_enteredClientGame ||
        !mounted ||
        transport == null ||
        (!spyReady && !gebetaReady && !fidelReady && !truthDareReady)) {
      return;
    }
    _enteredClientGame = true;
    final names =
        List<String>.from(publicState?['players'] as List? ?? const []);
    final session = GameSession(
      playerCount: names.length,
      playerNames: names,
      teamOnePlayers: List<String>.from(
          publicState?['teamOnePlayers'] as List? ?? const []),
      teamTwoPlayers: List<String>.from(
          publicState?['teamTwoPlayers'] as List? ?? const []),
      teamOneSeats:
          List<int>.from(publicState?['teamOneSeats'] as List? ?? const []),
      teamTwoSeats:
          List<int>.from(publicState?['teamTwoSeats'] as List? ?? const []),
      transport: transport,
      gameId: game as String,
    );
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => switch (game) {
        'spy' => NetworkSpyScreen(
            session: session,
            initialPublicState: publicState,
            initialPrivateState: privateState,
          ),
        'fidel_duel' => NetworkFidelDuelScreen(
            session: session,
            questions: const [],
            initialSnapshot: publicState,
          ),
        'truth_or_dare' => NetworkTruthOrDareScreen(
            session: session,
            prompts: const {},
            initialSnapshot: publicState,
          ),
        _ => NetworkGebetaScreen(
            session: session,
            initialSnapshot: publicState,
          ),
      },
    ));
  }

  Future<void> _startNetworkSpy() async {
    final transport = _transport;
    if (transport == null || !transport.isHost) return;
    final peers = transport.peers;
    if (peers.length < 2 || peers.any((peer) => !peer.connected)) return;
    final players = [
      transport.hostName,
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
    final players = [
      transport.hostName,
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

  Future<void> _startNetworkFidelDuel() async {
    final transport = _transport;
    if (transport == null || !transport.isHost) return;
    final peers = [...transport.peers]
      ..sort((a, b) => a.seat.compareTo(b.seat));
    if (peers.isEmpty || peers.any((peer) => !peer.connected)) return;
    final strings = AppStrings.of(context);
    final hostName = transport.hostName;
    final players = [hostName, ...peers.map((peer) => peer.name)];
    final data = DataService();
    await data.loadGameSets();
    if (!mounted) return;
    if (data.gameSets.isEmpty) {
      setState(() => _error = strings.text('network.noQuestionSets'));
      return;
    }
    final setup = await showDialog<({GameSet set, TeamSplit teams})>(
      context: context,
      builder: (context) => _NetworkFidelSetupDialog(
        players: players,
        sets: data.gameSets,
      ),
    );
    if (!mounted || setup == null) return;
    final currentPeers = [...transport.peers]
      ..sort((a, b) => a.seat.compareTo(b.seat));
    if (currentPeers.length != peers.length ||
        currentPeers.any((peer) => !peer.connected) ||
        currentPeers.map((peer) => peer.name).join('\u0000') !=
            peers.map((peer) => peer.name).join('\u0000')) {
      setState(() => _error = strings.text('network.lobbyChanged'));
      return;
    }
    transport.lockJoins();
    final scores = <String, int>{};
    final session = GameSession(
      playerCount: players.length,
      playerNames: players,
      teamOnePlayers: setup.teams.teamOne,
      teamTwoPlayers: setup.teams.teamTwo,
      teamOneSeats: setup.teams.teamOneSeats,
      teamTwoSeats: setup.teams.teamTwoSeats,
      gameId: 'fidel_duel',
      transport: transport,
      onScore: (player, points) => scores[player] = points,
      onComplete: () => _finishNetworkGame('fidel_duel', scores),
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NetworkFidelDuelScreen(
        session: session,
        questions: setup.set.questions,
      ),
    ));
  }

  Future<void> _startNetworkTruthOrDare() async {
    final transport = _transport;
    if (transport == null || !transport.isHost) return;
    final peers = [...transport.peers]
      ..sort((a, b) => a.seat.compareTo(b.seat));
    if (peers.isEmpty || peers.any((peer) => !peer.connected)) return;
    final strings = AppStrings.of(context);
    final players = [transport.hostName, ...peers.map((peer) => peer.name)];
    final pack = await TruthOrDareContentPack.load(
      AppLanguage.locale.value.languageCode,
    );
    if (!mounted) return;
    final currentPeers = [...transport.peers]
      ..sort((a, b) => a.seat.compareTo(b.seat));
    if (currentPeers.length != peers.length ||
        currentPeers.any((peer) => !peer.connected) ||
        currentPeers.map((peer) => peer.clientId).join('\u0000') !=
            peers.map((peer) => peer.clientId).join('\u0000')) {
      setState(() => _error = strings.text('network.lobbyChanged'));
      return;
    }
    transport.lockJoins();
    final scores = <String, int>{};
    final session = GameSession(
      playerCount: players.length,
      playerNames: players,
      gameId: 'truth_or_dare',
      transport: transport,
      onScore: (player, points) => scores[player] = points,
      onComplete: () => _finishNetworkGame('truth_or_dare', scores),
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NetworkTruthOrDareScreen(
        session: session,
        prompts: pack.family,
      ),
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
                hostName: transport.hostName,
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
                  final canStart =
                      peers.isNotEmpty && peers.every((peer) => peer.connected);
                  return SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: canStart ? _startNetworkTruthOrDare : null,
                      child: Text(strings.text('network.startTruthDare')),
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
                  final canStart =
                      peers.isNotEmpty && peers.every((peer) => peer.connected);
                  return SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: canStart ? _startNetworkFidelDuel : null,
                      child: Text(strings.text('network.startFidel')),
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

class _NetworkFidelSetupDialog extends StatefulWidget {
  const _NetworkFidelSetupDialog({required this.players, required this.sets});

  final List<String> players;
  final List<GameSet> sets;

  @override
  State<_NetworkFidelSetupDialog> createState() =>
      _NetworkFidelSetupDialogState();
}

class _NetworkFidelSetupDialogState extends State<_NetworkFidelSetupDialog> {
  late GameSet _selectedSet = widget.sets.first;
  late final List<bool> _teamOne =
      List.generate(widget.players.length, (index) => index.isEven);

  bool get _validTeams => _teamOne.contains(true) && _teamOne.contains(false);

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return AlertDialog(
      title: Text(strings.text('network.setupFidel')),
      content: SizedBox(
        width: 420,
        child: ListView(
          shrinkWrap: true,
          children: [
            DropdownButton<GameSet>(
              value: _selectedSet,
              isExpanded: true,
              items: [
                for (final set in widget.sets)
                  DropdownMenuItem(
                    value: set,
                    enabled: hasCompleteFidelNetworkSet(set.questions),
                    child: Text(strings.text('network.questionSet', {
                      'set': set.id,
                    })),
                  ),
              ],
              onChanged: (set) {
                if (set != null) setState(() => _selectedSet = set);
              },
            ),
            if (!hasCompleteFidelNetworkSet(_selectedSet.questions))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(strings.text('network.needSixQuestions')),
              ),
            for (var index = 0; index < widget.players.length; index++)
              DropdownButton<bool>(
                value: _teamOne[index],
                isExpanded: true,
                items: [
                  DropdownMenuItem(
                    value: true,
                    child: Text('${widget.players[index]} · '
                        '${strings.text('team.one')}'),
                  ),
                  DropdownMenuItem(
                    value: false,
                    child: Text('${widget.players[index]} · '
                        '${strings.text('team.two')}'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _teamOne[index] = value);
                },
              ),
            if (!_validTeams) Text(strings.text('players.teamsNeedPlayers')),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.text('common.cancel')),
        ),
        FilledButton(
          onPressed: _validTeams &&
                  hasCompleteFidelNetworkSet(_selectedSet.questions)
              ? () => Navigator.pop(context, (
                    set: _selectedSet,
                    teams: TeamSplit.fromAssignments(widget.players, _teamOne),
                  ))
              : null,
          child: Text(strings.text('common.start')),
        ),
      ],
    );
  }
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
