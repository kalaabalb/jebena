import 'dart:async';

import 'game_transport.dart';

/// In-process message transport for pass-the-phone sessions and tests.
///
/// A standalone instance loops messages back to itself. [pair] creates two
/// connected endpoints whose messages are delivered only to the other endpoint.
final class InProcessGameTransport implements GameTransport {
  InProcessGameTransport._({
    required StreamController<GameMessage> inbox,
    required void Function(GameMessage) deliver,
    required bool Function() peerIsClosed,
    required void Function() markClosed,
    required bool isHost,
    required int seat,
  })  : _inbox = inbox,
        _deliver = deliver,
        _peerIsClosed = peerIsClosed,
        _markClosed = markClosed,
        _isHost = isHost,
        _seat = seat;

  factory InProcessGameTransport() {
    late final InProcessGameTransport endpoint;
    final inbox = StreamController<GameMessage>.broadcast();
    endpoint = InProcessGameTransport._(
      inbox: inbox,
      deliver: (message) => inbox.add(message),
      peerIsClosed: () => endpoint._closed,
      markClosed: () {},
      isHost: true,
      seat: 0,
    );
    return endpoint;
  }

  static (InProcessGameTransport, InProcessGameTransport) pair() {
    final leftInbox = StreamController<GameMessage>.broadcast();
    final rightInbox = StreamController<GameMessage>.broadcast();
    var leftClosed = false;
    var rightClosed = false;
    final left = InProcessGameTransport._(
      inbox: leftInbox,
      deliver: (message) {
        if (rightClosed) throw StateError('The receiving endpoint is closed.');
        rightInbox.add(message);
      },
      peerIsClosed: () => rightClosed,
      markClosed: () => leftClosed = true,
      isHost: true,
      seat: 0,
    );
    final right = InProcessGameTransport._(
      inbox: rightInbox,
      deliver: (message) {
        if (leftClosed) throw StateError('The receiving endpoint is closed.');
        leftInbox.add(message);
      },
      peerIsClosed: () => leftClosed,
      markClosed: () => rightClosed = true,
      isHost: false,
      seat: 1,
    );
    return (left, right);
  }

  final StreamController<GameMessage> _inbox;
  final void Function(GameMessage) _deliver;
  final bool Function() _peerIsClosed;
  final void Function() _markClosed;
  final bool _isHost;
  final int _seat;
  bool _closed = false;

  @override
  Stream<GameMessage> get incoming => _inbox.stream;

  @override
  bool get isHost => _isHost;

  @override
  int? get seat => _seat;

  @override
  void send(GameMessage message) {
    if (_closed) throw StateError('This transport is closed.');
    if (_peerIsClosed()) throw StateError('The receiving endpoint is closed.');
    _deliver(message);
  }

  @override
  void sendToSeat(int seat, GameMessage message) => send(GameMessage(
        type: message.type,
        payload: message.payload,
        seat: seat,
        seq: message.seq,
      ));

  @override
  void publishSnapshot(
    Map<String, Object?> state, {
    Map<int, Map<String, Object?>> privateBySeat = const {},
  }) {
    send(GameMessage(type: 'state_snapshot', payload: {'state': state}));
    for (final entry in privateBySeat.entries) {
      sendToSeat(
        entry.key,
        GameMessage(
          type: 'private_state_snapshot',
          payload: {'state': entry.value},
        ),
      );
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _markClosed();
    unawaited(_inbox.close());
  }
}
