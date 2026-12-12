import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../game_transport.dart';

enum NetConnectionStatus { connected, reconnecting, closed }

class NetConnectionState {
  const NetConnectionState(this.status, {this.seat});

  final NetConnectionStatus status;
  final int? seat;
}

class NetPeer {
  const NetPeer({
    required this.seat,
    required this.clientId,
    required this.name,
    required this.connected,
  });

  final int seat;
  final String clientId;
  final String name;
  final bool connected;
}

/// WebSocket transport for one host and its LAN clients.
///
/// Hosts validate the room code, own the authoritative snapshots, and accept
/// only sequenced `intent` messages from clients. Client ids keep seat numbers
/// stable across reconnects. No socket is opened until [startHost] or
/// [connect] is called.
final class NetGameTransport implements GameTransport {
  NetGameTransport._host({
    required this.roomCode,
    required this.maxClients,
    required this.joinTimeout,
    required this.hostName,
  })  : _isHost = true,
        _clientId = '',
        _playerName = '',
        _serverAddress = null,
        _serverPort = 0;

  NetGameTransport._client({
    required String serverAddress,
    required int serverPort,
    required this.roomCode,
    required String clientId,
    required String playerName,
  })  : _isHost = false,
        _clientId = clientId,
        _playerName = playerName,
        _serverAddress = serverAddress,
        _serverPort = serverPort,
        hostName = '',
        joinTimeout = const Duration(seconds: 5),
        maxClients = 0;

  final bool _isHost;
  final int maxClients;
  final String _clientId;
  final String _playerName;
  final String? _serverAddress;
  final int _serverPort;
  final String roomCode;
  final String hostName;
  final Duration joinTimeout;

  final StreamController<GameMessage> _incoming =
      StreamController<GameMessage>.broadcast();
  final StreamController<NetConnectionState> _connectionEvents =
      StreamController<NetConnectionState>.broadcast();
  final StreamController<List<NetPeer>> _lobbyEvents =
      StreamController<List<NetPeer>>.broadcast();
  final Map<int, WebSocket> _hostSockets = {};
  final Map<int, String> _clientIdsBySeat = {};
  final Map<String, int> _seatsByClientId = {};
  final Map<int, String> _namesBySeat = {};
  final Map<int, int> _lastClientSeqBySeat = {};
  final Map<int, Map<String, Object?>> _privateSnapshots = {};

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _serverSubscription;
  StreamSubscription<dynamic>? _clientSubscription;
  WebSocket? _clientSocket;
  Timer? _reconnectTimer;
  int? _seat;
  int _clientSeq = 0;
  int _serverSeq = 0;
  int _clientAttempt = 0;
  int _retryDelayMs = 250;
  bool _closed = false;
  bool _hostTerminated = false;
  bool _joinsLocked = false;
  Map<String, Object?>? _latestSnapshot;
  List<NetPeer> _lobby = const [];
  NetConnectionState _state =
      const NetConnectionState(NetConnectionStatus.reconnecting);

  static Future<NetGameTransport> startHost({
    required String roomCode,
    String hostName = 'Host',
    InternetAddress? address,
    int port = 0,
    int maxClients = 12,
    Duration joinTimeout = const Duration(seconds: 5),
  }) async {
    _validateRoomCode(roomCode);
    if (maxClients < 1 || maxClients > 12) {
      throw ArgumentError.value(maxClients, 'maxClients', 'Use 1 to 12.');
    }
    if (joinTimeout <= Duration.zero) {
      throw ArgumentError.value(joinTimeout, 'joinTimeout');
    }
    final transport = NetGameTransport._host(
      roomCode: roomCode,
      maxClients: maxClients,
      joinTimeout: joinTimeout,
      hostName: _boundedName(hostName),
    );
    final server = await HttpServer.bind(
      address ?? InternetAddress.anyIPv4,
      port,
      shared: false,
    );
    transport._server = server;
    transport._setConnectionState(NetConnectionStatus.connected);
    transport._serverSubscription = server.listen(
      transport._handleRequest,
      onError: (_) => transport._setConnectionState(
        NetConnectionStatus.reconnecting,
      ),
    );
    return transport;
  }

  static NetGameTransport client({
    required String serverAddress,
    required int serverPort,
    required String roomCode,
    required String clientId,
    required String playerName,
  }) {
    _validateRoomCode(roomCode);
    if (serverPort < 1 || serverPort > 65535) {
      throw ArgumentError.value(serverPort, 'serverPort');
    }
    if (clientId.trim().isEmpty || clientId.length > 128) {
      throw ArgumentError.value(clientId, 'clientId');
    }
    return NetGameTransport._client(
      serverAddress: serverAddress,
      serverPort: serverPort,
      roomCode: roomCode,
      clientId: clientId,
      playerName: playerName.trim().isEmpty ? 'Player' : playerName.trim(),
    );
  }

  Future<void> connect() async {
    if (_isHost) {
      throw StateError('A host transport cannot connect as a client.');
    }
    if (_closed) return;
    await _connectClient(rethrowOnFailure: true);
  }

  String get clientId => _clientId;
  @override
  int? get seat => _seat;
  InternetAddress? get boundAddress => _server?.address;
  int? get port => _server?.port;
  @override
  bool get isHost => _isHost;
  NetConnectionState get connectionState => _state;
  List<NetPeer> get peers => List.unmodifiable(_lobby);

  Stream<NetConnectionState> get connectionStates => _connectionEvents.stream;
  Stream<List<NetPeer>> get lobbyChanges => _lobbyEvents.stream;

  /// Prevents new identities from joining once the host starts a game.
  /// Previously assigned clients may still reconnect to their seats.
  void lockJoins() {
    if (!_isHost) throw StateError('Only the host can lock joins.');
    if (_closed) return;
    _joinsLocked = true;
  }

  @override
  Stream<GameMessage> get incoming => _incoming.stream;

  /// Reconnects the client after closing its current WebSocket.
  /// Its client id is retained, so the host reassigns the same seat.
  Future<void> disconnect() async {
    if (_isHost || _closed) return;
    final socket = _clientSocket;
    _clientSocket = null;
    _setConnectionState(NetConnectionStatus.reconnecting, seat: _seat);
    if (socket != null) {
      try {
        await socket.close(WebSocketStatus.goingAway, 'reconnecting');
      } catch (_) {
        // A transport close race is surfaced as reconnecting and retried.
      }
    }
    _scheduleReconnect();
  }

  /// Stores and broadcasts the current authoritative public state.
  /// Per-seat snapshots are delivered privately and replayed on reconnect.
  @override
  void publishSnapshot(
    Map<String, Object?> state, {
    Map<int, Map<String, Object?>> privateBySeat = const {},
  }) {
    if (!_isHost || _closed) return;
    _latestSnapshot = Map<String, Object?>.unmodifiable(state);
    _privateSnapshots
      ..clear()
      ..addAll(privateBySeat.map(
        (seat, snapshot) =>
            MapEntry(seat, Map<String, Object?>.unmodifiable(snapshot)),
      ));
    send(GameMessage(type: 'state_snapshot', payload: {'state': state}));
    for (final entry in _privateSnapshots.entries) {
      sendToSeat(
        entry.key,
        GameMessage(
          type: 'private_state_snapshot',
          payload: {'state': entry.value},
        ),
      );
    }
  }

  /// Sends private state or a private game event to a single connected seat.
  @override
  void sendToSeat(int seat, GameMessage message) {
    if (!_isHost || _closed) return;
    final socket = _hostSockets[seat];
    if (socket == null) return;
    _sendHostSocket(
      seat,
      socket,
      GameMessage(
        type: message.type,
        payload: message.payload,
        seat: 0,
        seq: ++_serverSeq,
      ),
    );
  }

  @override
  void send(GameMessage message) {
    if (_closed) {
      _setConnectionState(NetConnectionStatus.closed, seat: _seat);
      return;
    }
    if (_isHost) {
      final serverMessage = GameMessage(
        type: message.type,
        payload: message.payload,
        seat: 0,
        seq: ++_serverSeq,
      );
      for (final entry in _hostSockets.entries.toList()) {
        _sendHostSocket(entry.key, entry.value, serverMessage);
      }
      return;
    }

    final socket = _clientSocket;
    if (socket == null || _state.status != NetConnectionStatus.connected) {
      _setConnectionState(NetConnectionStatus.reconnecting, seat: _seat);
      return;
    }
    final clientMessage = GameMessage(
      type: 'intent',
      payload: message.type == 'intent'
          ? message.payload
          : {'event': message.toJson()},
      seat: _seat,
      seq: ++_clientSeq,
    );
    _sendClientSocket(socket, clientMessage);
  }

  void _handleRequest(HttpRequest request) {
    if (_closed) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      unawaited(request.response.close());
      return;
    }
    if (request.uri.path != '/game' ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.notFound;
      unawaited(request.response.close());
      return;
    }
    unawaited(_upgradeAndListen(request));
  }

  Future<void> _upgradeAndListen(HttpRequest request) async {
    WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } catch (_) {
      return;
    }
    String? clientId;
    int? seat;
    var closedBeforeJoin = false;
    final joinTimer = Timer(joinTimeout, () {
      if (seat == null) {
        closedBeforeJoin = true;
        _closeSocket(socket, WebSocketStatus.policyViolation, 'join_timeout');
      }
    });
    socket.listen(
      (data) {
        if (closedBeforeJoin) return;
        if (_isFrameTooLarge(data)) {
          closedBeforeJoin = true;
          joinTimer.cancel();
          _closeSocket(
            socket,
            WebSocketStatus.messageTooBig,
            'frame_too_large',
          );
          return;
        }
        if (seat == null) {
          final joined = _acceptJoin(socket, data);
          if (joined != null) {
            joinTimer.cancel();
            seat = joined.seat;
            clientId = joined.clientId;
          }
          return;
        }
        _acceptIntent(data, seat!);
      },
      onError: (_) {},
      onDone: () {
        joinTimer.cancel();
        final currentSeat = seat;
        final currentClientId = clientId;
        if (currentSeat != null && currentClientId != null) {
          _removePeer(currentSeat, currentClientId, socket);
        }
      },
      cancelOnError: true,
    );
  }

  NetPeer? _acceptJoin(WebSocket socket, Object? raw) {
    final join = _decodeMessage(raw);
    if (join == null || join.type != 'join') {
      _rejectJoin(socket, 'invalid_join');
      return null;
    }
    if (join.payload['code'] != roomCode) {
      _rejectJoin(socket, 'wrong_code');
      return null;
    }
    final id = join.payload['clientId'];
    final name = join.payload['name'];
    if (id is! String ||
        id.trim().isEmpty ||
        id.length > 128 ||
        name is! String) {
      _rejectJoin(socket, 'invalid_player');
      return null;
    }
    final existingSeat = _seatsByClientId[id];
    if (_joinsLocked && existingSeat == null) {
      _rejectJoin(socket, 'game_started');
      return null;
    }
    final seat = existingSeat ?? _findFreeSeat();
    if (seat == null) {
      _rejectJoin(socket, 'room_full');
      return null;
    }
    final oldSocket = _hostSockets[seat];
    if (oldSocket != null && !identical(oldSocket, socket)) {
      _closeSocket(oldSocket, WebSocketStatus.goingAway, 'seat_rejoined');
    }
    final peer = NetPeer(
      seat: seat,
      clientId: id,
      name: _uniqueName(name, seat),
      connected: true,
    );
    _clientIdsBySeat[seat] = id;
    _seatsByClientId[id] = seat;
    _namesBySeat[seat] = peer.name;
    _hostSockets[seat] = socket;
    _lastClientSeqBySeat[seat] = 0;
    _publishLobby();
    _setConnectionState(NetConnectionStatus.connected, seat: seat);
    _sendHostSocket(
      seat,
      socket,
      GameMessage(
          type: 'joined', payload: {'seat': seat}, seat: 0, seq: ++_serverSeq),
    );
    _sendCurrentSnapshot(socket, seat);
    return peer;
  }

  String _uniqueName(String requested, int seat) {
    final base = _boundedName(requested);
    final used = <String>{
      if (seat != 0) hostName.toLowerCase(),
      for (final entry in _namesBySeat.entries)
        if (entry.key != seat) entry.value.toLowerCase(),
    };
    if (!used.contains(base.toLowerCase())) return base;
    for (var suffix = 2;; suffix++) {
      final tail = ' $suffix';
      final prefixLength = 32 - tail.length;
      final baseLength =
          base.length > prefixLength ? prefixLength : base.length;
      final candidate = '${base.substring(0, baseLength)}$tail';
      if (!used.contains(candidate.toLowerCase())) return candidate;
    }
  }

  static String _boundedName(String value) {
    final trimmed = value.trim();
    final name = trimmed.isEmpty ? 'Player' : trimmed;
    return name.length > 32 ? name.substring(0, 32) : name;
  }

  int? _findFreeSeat() {
    for (var seat = 1; seat <= maxClients; seat++) {
      if (!_clientIdsBySeat.containsKey(seat)) return seat;
    }
    return null;
  }

  void _rejectJoin(WebSocket socket, String reason) {
    _sendSocketMessage(
      socket,
      GameMessage(
        type: 'join_rejected',
        payload: {'reason': reason},
        seat: 0,
        seq: ++_serverSeq,
      ),
    );
    _closeSocket(socket, WebSocketStatus.policyViolation, reason);
  }

  void _acceptIntent(Object? raw, int seat) {
    final message = _decodeMessage(raw);
    if (message == null || message.type != 'intent') return;
    final lastSeq = _lastClientSeqBySeat[seat] ?? 0;
    if (message.seq <= lastSeq) return;
    _lastClientSeqBySeat[seat] = message.seq;
    _incoming.add(GameMessage(
      type: 'intent',
      payload: message.payload,
      seat: seat,
      seq: message.seq,
    ));
  }

  void _sendCurrentSnapshot(WebSocket socket, int seat) {
    final snapshot = _latestSnapshot;
    if (snapshot != null) {
      _sendHostSocket(
        seat,
        socket,
        GameMessage(
          type: 'state_snapshot',
          payload: {'state': snapshot},
          seat: 0,
          seq: ++_serverSeq,
        ),
      );
    }
    final privateSnapshot = _privateSnapshots[seat];
    if (privateSnapshot != null) {
      _sendHostSocket(
        seat,
        socket,
        GameMessage(
          type: 'private_state_snapshot',
          payload: {'state': privateSnapshot},
          seat: 0,
          seq: ++_serverSeq,
        ),
      );
    }
  }

  void _removePeer(int seat, String clientId, WebSocket socket) {
    if (_clientIdsBySeat[seat] != clientId ||
        !identical(_hostSockets[seat], socket)) {
      return;
    }
    _hostSockets.remove(seat);
    _publishLobby();
    _setConnectionState(NetConnectionStatus.reconnecting, seat: seat);
  }

  void _publishLobby() {
    _lobby = [
      for (final entry in _clientIdsBySeat.entries)
        NetPeer(
          seat: entry.key,
          clientId: entry.value,
          name: _namesBySeat[entry.key] ?? 'Player',
          connected: _hostSockets.containsKey(entry.key),
        ),
    ]..sort((a, b) => a.seat.compareTo(b.seat));
    _lobbyEvents.add(_lobby);
  }

  Future<void> _connectClient({required bool rethrowOnFailure}) async {
    if (_closed || _hostTerminated) return;
    final attempt = ++_clientAttempt;
    _setConnectionState(NetConnectionStatus.reconnecting, seat: _seat);
    WebSocket socket;
    try {
      socket = await WebSocket.connect(
        'ws://$_serverAddress:$_serverPort/game',
      );
      if (_closed || attempt != _clientAttempt) {
        _closeSocket(socket, WebSocketStatus.goingAway, 'cancelled');
        return;
      }
      _clientSocket = socket;
      final joined = Completer<void>();
      _clientSubscription = socket.listen(
        (data) => _handleClientFrame(data, attempt, joined),
        onError: (_) => _handleClientSocketEnded(socket, attempt),
        onDone: () => _handleClientSocketEnded(socket, attempt),
        cancelOnError: true,
      );
      socket.add(jsonEncode(GameMessage(
        type: 'join',
        payload: {
          'code': roomCode,
          'clientId': _clientId,
          'name': _playerName,
          if (_seat != null) 'seat': _seat,
        },
      ).toJson()));
      await joined.future.timeout(const Duration(seconds: 8));
      _retryDelayMs = 250;
    } catch (error) {
      if (attempt == _clientAttempt && !_closed) {
        final current = _clientSocket;
        _clientSocket = null;
        if (current != null) {
          _closeSocket(current, WebSocketStatus.goingAway, 'join_failed');
        }
        _setConnectionState(
          _hostTerminated
              ? NetConnectionStatus.closed
              : NetConnectionStatus.reconnecting,
          seat: _seat,
        );
        if (rethrowOnFailure) {
          rethrow;
        }
        if (!_hostTerminated) _scheduleReconnect();
      }
    }
  }

  void _handleClientFrame(Object? raw, int attempt, Completer<void> joined) {
    if (attempt != _clientAttempt) return;
    if (_isFrameTooLarge(raw)) {
      _closeSocket(
        _clientSocket,
        WebSocketStatus.messageTooBig,
        'frame_too_large',
      );
      return;
    }
    final message = _decodeMessage(raw);
    if (message == null) return;
    if (message.type == 'join_rejected') {
      _hostTerminated = true;
      final reason = message.payload['reason']?.toString() ?? 'join_rejected';
      if (!joined.isCompleted) joined.completeError(StateError(reason));
      _setConnectionState(NetConnectionStatus.closed, seat: _seat);
      return;
    }
    if (message.type == 'joined') {
      final seat = message.payload['seat'];
      if (seat is! int) {
        if (!joined.isCompleted) {
          joined.completeError(StateError('No seat in join response.'));
        }
        return;
      }
      _seat = seat;
      _setConnectionState(NetConnectionStatus.connected, seat: seat);
      if (!joined.isCompleted) joined.complete();
      return;
    }
    if (message.type == 'host_closed') {
      _hostTerminated = true;
      _closed = true;
      _setConnectionState(NetConnectionStatus.closed, seat: _seat);
      _closeSocket(_clientSocket, WebSocketStatus.goingAway, 'host_closed');
      _closeControllers();
      return;
    }
    _incoming.add(message);
  }

  void _handleClientSocketEnded(WebSocket socket, int attempt) {
    if (attempt != _clientAttempt || !identical(socket, _clientSocket)) return;
    _clientSocket = null;
    _clientSubscription = null;
    if (_closed || _hostTerminated) return;
    _setConnectionState(NetConnectionStatus.reconnecting, seat: _seat);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_closed || _hostTerminated || _isHost) return;
    _reconnectTimer?.cancel();
    final delay = _retryDelayMs;
    _retryDelayMs = (_retryDelayMs * 2).clamp(250, 8000).toInt();
    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      _reconnectTimer = null;
      unawaited(_connectClient(rethrowOnFailure: false));
    });
  }

  void _setConnectionState(NetConnectionStatus status, {int? seat}) {
    _state = NetConnectionState(status, seat: seat ?? _seat);
    if (!_connectionEvents.isClosed) _connectionEvents.add(_state);
  }

  void _sendHostSocket(int? seat, WebSocket socket, GameMessage message) {
    try {
      socket.add(jsonEncode(message.toJson()));
    } catch (_) {
      _setConnectionState(NetConnectionStatus.reconnecting, seat: seat);
      _closeSocket(socket, WebSocketStatus.goingAway, 'send_failed');
    }
  }

  void _sendClientSocket(WebSocket socket, GameMessage message) {
    try {
      socket.add(jsonEncode(message.toJson()));
    } catch (_) {
      _clientSocket = null;
      _setConnectionState(NetConnectionStatus.reconnecting, seat: _seat);
      _closeSocket(socket, WebSocketStatus.goingAway, 'send_failed');
      _scheduleReconnect();
    }
  }

  static GameMessage? _decodeMessage(Object? raw) {
    try {
      final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
      return GameMessage.fromJson(Map<String, Object?>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  static bool _isFrameTooLarge(Object? raw) {
    if (raw is String) return utf8.encode(raw).length > 16 * 1024;
    return raw is List<int> && raw.length > 16 * 1024;
  }

  static void _sendSocketMessage(WebSocket socket, GameMessage message) {
    try {
      socket.add(jsonEncode(message.toJson()));
    } catch (_) {
      // Socket races are represented as connection state by the owner.
    }
  }

  static void _closeSocket(
    WebSocket? socket,
    int code,
    String reason,
  ) {
    if (socket == null) return;
    try {
      unawaited(socket.close(code, reason));
    } catch (_) {
      // The socket may have closed between the state check and close call.
    }
  }

  static void _validateRoomCode(String roomCode) {
    if (!RegExp(r'^\d{4}$').hasMatch(roomCode)) {
      throw ArgumentError.value(roomCode, 'roomCode', 'Use four digits.');
    }
  }

  void _closeControllers() {
    unawaited(_incoming.close());
    unawaited(_connectionEvents.close());
    unawaited(_lobbyEvents.close());
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _hostTerminated = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _setConnectionState(NetConnectionStatus.closed, seat: _seat);
    if (_isHost) {
      final closedMessage = GameMessage(
        type: 'host_closed',
        seat: 0,
        seq: ++_serverSeq,
      );
      for (final socket in _hostSockets.values.toList()) {
        _sendSocketMessage(socket, closedMessage);
        _closeSocket(socket, WebSocketStatus.goingAway, 'host_closed');
      }
      _hostSockets.clear();
      final server = _server;
      _server = null;
      if (server != null) unawaited(server.close(force: true));
      unawaited(_serverSubscription?.cancel());
    } else {
      _clientAttempt++;
      _closeSocket(_clientSocket, WebSocketStatus.goingAway, 'client_closed');
      _clientSocket = null;
      unawaited(_clientSubscription?.cancel());
      _clientSubscription = null;
    }
    _closeControllers();
  }
}
