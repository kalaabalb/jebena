import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/net/room_discovery.dart';

void main() {
  test('discovery query and reply parse independently from UDP', () {
    final query = RoomDiscoveryProtocol.query('0427');
    expect(RoomDiscoveryProtocol.queryCode(query), '0427');
    expect(RoomDiscoveryProtocol.queryCode(utf8.encode('{}')), isNull);
    expect(
      RoomDiscoveryProtocol.queryCode(
        utf8.encode('{"type":"jebena_room_query","code":"42"}'),
      ),
      isNull,
    );

    final reply = RoomDiscoveryProtocol.reply('0427', 49321);
    expect(RoomDiscoveryProtocol.replyPort(reply, '0427'), 49321);
    expect(RoomDiscoveryProtocol.replyPort(reply, '1111'), isNull);
    expect(
      RoomDiscoveryProtocol.replyPort(
        utf8.encode(
          '{"type":"jebena_room_reply","code":"0427","port":0}',
        ),
        '0427',
      ),
      isNull,
    );
  });

  test('room codes always contain four digits including leading zeroes', () {
    final code = generateRoomCode(random: Random(0));
    expect(code, matches(RegExp(r'^\d{4}$')));
  });
}
