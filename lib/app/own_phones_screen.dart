import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/net/net_game_transport.dart';
import '../core/net/room_discovery.dart';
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
  String? _roomCode;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _addressController.dispose();
    _portController.dispose();
    _transport?.close();
    final discovery = _discoveryHost;
    if (discovery != null) unawaited(discovery.close());
    super.dispose();
  }

  Future<void> _host() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    NetGameTransport? transport;
    try {
      final code = generateRoomCode();
      transport = await NetGameTransport.startHost(
        roomCode: code,
        maxClients: 12,
      );
      final discovery = await RoomDiscoveryHost.start(
        roomCode: code,
        serverPort: transport.port!,
      );
      if (!mounted) {
        transport.close();
        await discovery.close();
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
          throw const FormatException(
              'Enter the host port shown on its phone.');
        }
        port = parsedPort;
      } else {
        final found = await discoverRoom(code);
        if (found == null) {
          throw StateError('No room answered. Enter the host IP and port.');
        }
        address = found.address;
        port = found.port;
      }
      transport = NetGameTransport.client(
        serverAddress: address,
        serverPort: port,
        roomCode: code,
        clientId: _newClientId(),
        playerName: _nameController.text.trim().isEmpty
            ? strings.text('network.defaultName')
            : _nameController.text.trim(),
      );
      await transport.connect();
      if (!mounted) {
        transport.close();
        return;
      }
      setState(() => _transport = transport);
    } catch (error) {
      transport?.close();
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
