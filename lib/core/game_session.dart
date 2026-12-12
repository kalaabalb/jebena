import 'game_transport.dart';
import 'in_process_game_transport.dart';

class GameSession {
  GameSession({
    required this.playerCount,
    this.playerNames = const [],
    this.teamOnePlayers = const [],
    this.teamTwoPlayers = const [],
    this.teamOneSeats = const [],
    this.teamTwoSeats = const [],
    this.gameId,
    this.avatarIds = const [],
    this.roundNumber = 1,
    GameTransport? transport,
    this.onScore,
    this.onComplete,
  }) : transport = transport ?? InProcessGameTransport();

  final int playerCount;
  final List<String> playerNames;
  final List<String> teamOnePlayers;
  final List<String> teamTwoPlayers;
  final List<int> teamOneSeats;
  final List<int> teamTwoSeats;
  final List<int> avatarIds;
  final String? gameId;
  final int roundNumber;
  final GameTransport transport;
  final void Function(String player, int points)? onScore;
  final void Function()? onComplete;

  bool get isHost => transport.isHost;
  int get localSeat => transport.seat ?? 0;
  Stream<GameMessage> get messages => transport.incoming;

  void sendMessage(GameMessage message) => transport.send(message);

  void sendToSeat(int seat, GameMessage message) =>
      transport.sendToSeat(seat, message);

  void publishSnapshot(
    Map<String, Object?> state, {
    Map<int, Map<String, Object?>> privateBySeat = const {},
  }) =>
      transport.publishSnapshot(state, privateBySeat: privateBySeat);

  void reportScore(String player, int points) {
    transport.send(GameMessage.scoreReported(
      player: player,
      points: points,
      roundNumber: roundNumber,
    ));
    onScore?.call(player, points);
  }

  void completeRound() {
    transport.send(GameMessage.roundCompleted(roundNumber: roundNumber));
    transport.close();
    onComplete?.call();
  }
}
