import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const int roomDiscoveryPort = 46217;

class DiscoveredRoom {
  const DiscoveredRoom({required this.address, required this.port});

  final String address;
  final int port;
}

/// Wire format helpers are independent of UDP, so discovery can be tested
/// without requiring a Wi-Fi interface or broadcast-capable test runner.
abstract final class RoomDiscoveryProtocol {
  static Uint8List query(String roomCode) => Uint8List.fromList(
        utf8.encode(
            jsonEncode({'type': 'jebena_room_query', 'code': roomCode})),
      );

  static String? queryCode(List<int> data) {
    final message = _decode(data);
    if (message?['type'] != 'jebena_room_query') return null;
    final code = message?['code'];
    return code is String && RegExp(r'^\d{4}$').hasMatch(code) ? code : null;
  }

  static Uint8List reply(String roomCode, int serverPort) => Uint8List.fromList(
        utf8.encode(jsonEncode({
          'type': 'jebena_room_reply',
          'code': roomCode,
          'port': serverPort,
        })),
      );

  static int? replyPort(List<int> data, String expectedRoomCode) {
    final message = _decode(data);
    if (message?['type'] != 'jebena_room_reply' ||
        message?['code'] != expectedRoomCode) {
      return null;
    }
    final port = message?['port'];
    return port is int && port > 0 && port <= 65535 ? port : null;
  }

  static DiscoveredRoom? parseReply(
    List<int> data,
    String sourceAddress,
    String expectedRoomCode,
  ) {
    final port = replyPort(data, expectedRoomCode);
    final address = InternetAddress.tryParse(sourceAddress);
    if (port == null || address == null) return null;
    return DiscoveredRoom(address: address.address, port: port);
  }

  static Map<String, dynamic>? _decode(List<int> data) {
    try {
      final value = jsonDecode(utf8.decode(data));
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }
}

/// Keeps the first valid answer while rejecting malformed or wrong-code
/// datagrams. This selection logic can be tested without opening a UDP socket.
final class RoomDiscoverySelector {
  RoomDiscoverySelector(this.roomCode);

  final String roomCode;
  DiscoveredRoom? _selected;

  DiscoveredRoom? accept(List<int> packet, String sourceAddress) {
    if (_selected != null) return null;
    _selected = RoomDiscoveryProtocol.parseReply(
      packet,
      sourceAddress,
      roomCode,
    );
    return _selected;
  }
}

String generateRoomCode({Random? random}) {
  final source = random ?? Random.secure();
  return List<String>.generate(4, (_) => source.nextInt(10).toString()).join();
}

/// UDP host responder. Construct it only after the host chooses to open a room.
final class RoomDiscoveryHost {
  RoomDiscoveryHost._(this.roomCode, this.serverPort, this._socket) {
    _subscription = _socket.listen(_onSocketEvent);
  }

  final String roomCode;
  final int serverPort;
  final RawDatagramSocket _socket;
  late final StreamSubscription<RawSocketEvent> _subscription;

  static Future<RoomDiscoveryHost> start({
    required String roomCode,
    required int serverPort,
    InternetAddress? address,
    int discoveryPort = roomDiscoveryPort,
  }) async {
    if (!RegExp(r'^\d{4}$').hasMatch(roomCode)) {
      throw ArgumentError.value(roomCode, 'roomCode');
    }
    if (serverPort < 1 || serverPort > 65535) {
      throw ArgumentError.value(serverPort, 'serverPort');
    }
    final socket = await RawDatagramSocket.bind(
      address ?? InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
    );
    return RoomDiscoveryHost._(roomCode, serverPort, socket);
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    Datagram? datagram;
    while ((datagram = _socket.receive()) != null) {
      final packet = datagram!;
      if (RoomDiscoveryProtocol.queryCode(packet.data) != roomCode) continue;
      _socket.send(
        RoomDiscoveryProtocol.reply(roomCode, serverPort),
        packet.address,
        packet.port,
      );
    }
  }

  Future<void> close() async {
    await _subscription.cancel();
    _socket.close();
  }
}

/// Finds the first room that answers a LAN broadcast. Returns null on timeout;
/// callers can then offer direct IP entry.
Future<DiscoveredRoom?> discoverRoom(
  String roomCode, {
  Duration timeout = const Duration(seconds: 2),
  InternetAddress? broadcastAddress,
  int discoveryPort = roomDiscoveryPort,
}) async {
  if (!RegExp(r'^\d{4}$').hasMatch(roomCode)) {
    throw ArgumentError.value(roomCode, 'roomCode');
  }
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  final result = Completer<DiscoveredRoom?>();
  final selector = RoomDiscoverySelector(roomCode);
  final subscription = socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    Datagram? datagram;
    while ((datagram = socket.receive()) != null) {
      final packet = datagram!;
      final room = selector.accept(packet.data, packet.address.address);
      if (room != null && !result.isCompleted) {
        result.complete(room);
      }
    }
  });
  try {
    socket.send(
      RoomDiscoveryProtocol.query(roomCode),
      broadcastAddress ?? InternetAddress('255.255.255.255'),
      discoveryPort,
    );
    return await result.future.timeout(timeout, onTimeout: () => null);
  } finally {
    await subscription.cancel();
    socket.close();
  }
}

Future<List<String>> localIpv4Addresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  );
  return [
    for (final interface in interfaces)
      for (final address in interface.addresses)
        if (!address.isLoopback && !address.isLinkLocal) address.address,
  ];
}
