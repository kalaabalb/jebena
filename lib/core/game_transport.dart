import 'dart:async';

/// Message path used by games through their session, independent of transport.
abstract interface class GameTransport {
  Stream<GameMessage> get incoming;

  bool get isHost;

  int? get seat;

  void send(GameMessage message);

  void sendToSeat(int seat, GameMessage message);

  void publishSnapshot(
    Map<String, Object?> state, {
    Map<int, Map<String, Object?>> privateBySeat = const {},
  });

  void close();
}

/// Small JSON-safe event exchanged between a game and its session peers.
class GameMessage {
  GameMessage({
    required this.type,
    Map<String, Object?> payload = const {},
    this.seat,
    this.seq = 0,
  }) : payload = Map<String, Object?>.unmodifiable(payload);

  final String type;
  final Map<String, Object?> payload;
  final int? seat;
  final int seq;

  Map<String, Object?> toJson() => {
        'type': type,
        'payload': payload,
        'seat': seat,
        'seq': seq,
      };

  factory GameMessage.fromJson(Map<String, Object?> json) {
    final payload = json['payload'];
    return GameMessage(
      type: json['type']! as String,
      payload: payload == null
          ? const {}
          : Map<String, Object?>.from(payload as Map),
      seat: json['seat'] as int?,
      seq: json['seq'] as int? ?? 0,
    );
  }

  factory GameMessage.scoreReported({
    required String player,
    required int points,
    required int roundNumber,
  }) =>
      GameMessage(
        type: 'score_reported',
        payload: {
          'player': player,
          'points': points,
          'round': roundNumber,
        },
      );

  factory GameMessage.roundCompleted({required int roundNumber}) => GameMessage(
        type: 'round_completed',
        payload: {'round': roundNumber},
      );

  @override
  bool operator ==(Object other) =>
      other is GameMessage &&
      other.type == type &&
      other.seat == seat &&
      other.seq == seq &&
      _mapEquals(other.payload, payload);

  @override
  int get hashCode => Object.hash(
        type,
        seat,
        seq,
        payload.entries.fold<int>(
          0,
          (hash, entry) => hash ^ Object.hash(entry.key, entry.value),
        ),
      );

  static bool _mapEquals(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }
}
