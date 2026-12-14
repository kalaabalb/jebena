import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/game_transport.dart';

class NetworkTruthOrDareScreen extends StatefulWidget {
  const NetworkTruthOrDareScreen({
    required this.session,
    required this.prompts,
    this.initialSnapshot,
    super.key,
  });

  final GameSession session;
  final Map<String, List<String>> prompts;
  final Map<String, Object?>? initialSnapshot;

  @override
  State<NetworkTruthOrDareScreen> createState() =>
      _NetworkTruthOrDareScreenState();
}

class _NetworkTruthOrDareScreenState extends State<NetworkTruthOrDareScreen> {
  late final StreamSubscription<GameMessage> _messages;
  final Random _random = Random();
  int _playerIndex = 0;
  String? _prompt;
  String? _kind;
  bool _finished = false;
  bool _reported = false;

  bool get _isHost => widget.session.isHost;
  int get _localSeat => widget.session.localSeat;

  @override
  void initState() {
    super.initState();
    _messages = widget.session.messages.listen(_onMessage);
    if (_isHost) {
      if ((widget.prompts['truth']?.isEmpty ?? true) ||
          (widget.prompts['dare']?.isEmpty ?? true)) {
        throw ArgumentError('Truth or Dare needs truth and dare prompts.');
      }
      _publish();
    } else {
      _readSnapshot(widget.initialSnapshot);
    }
  }

  String _playerName(int seat, AppStrings strings) =>
      seat < widget.session.playerNames.length
          ? widget.session.playerNames[seat]
          : strings.text('players.name', {'index': seat + 1});

  void _onMessage(GameMessage message) {
    if (!mounted) return;
    if (_isHost && message.type == 'intent') {
      final kind = message.payload['kind'];
      if (message.payload['action'] == 'choose' &&
          kind is String &&
          (kind == 'truth' || kind == 'dare') &&
          message.seat == _playerIndex) {
        _choose(kind);
      }
    } else if (!_isHost && message.type == 'state_snapshot') {
      final state = message.payload['state'];
      if (state is Map) _readSnapshot(Map<String, Object?>.from(state));
    }
  }

  void _readSnapshot(Map<String, Object?>? state) {
    if (state == null || state['game'] != 'truth_or_dare') return;
    setState(() {
      _playerIndex = state['playerIndex'] as int? ?? 0;
      _kind = state['kind'] as String?;
      _prompt = state['prompt'] as String?;
      _finished = state['finished'] as bool? ?? false;
    });
  }

  void _choose(String kind) {
    if (!_isHost || _finished || _prompt != null) return;
    final available = widget.prompts[kind];
    if (available == null || available.isEmpty) return;
    setState(() {
      _kind = kind;
      _prompt = available[_random.nextInt(available.length)];
    });
    _publish();
  }

  void _chooseFromPhone(String kind) {
    if (_isHost || _finished || _prompt != null || _localSeat != _playerIndex) {
      return;
    }
    widget.session.sendMessage(GameMessage(
      type: 'intent',
      payload: {'action': 'choose', 'kind': kind},
    ));
  }

  void _nextPlayer() {
    if (!_isHost || _finished) return;
    setState(() {
      _playerIndex = (_playerIndex + 1) % widget.session.playerCount;
      _prompt = null;
      _kind = null;
    });
    _publish();
  }

  void _finishRound() {
    if (!_isHost || _reported) return;
    _reported = true;
    setState(() => _finished = true);
    _publish();
    for (var seat = 0; seat < widget.session.playerCount; seat++) {
      widget.session.reportScore(_playerName(seat, AppStrings.of(context)), 0);
    }
    widget.session.completeRound();
  }

  void _publish() {
    if (!_isHost) return;
    widget.session.publishSnapshot({
      'game': 'truth_or_dare',
      'players': widget.session.playerNames,
      'playerIndex': _playerIndex,
      'kind': _kind,
      'prompt': _prompt,
      'finished': _finished,
    });
  }

  @override
  void dispose() {
    unawaited(_messages.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isCurrentPlayer = _localSeat == _playerIndex;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.truthDare'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              strings.text('truthDare.player', {
                'player': _playerName(_playerIndex, strings),
              }),
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (_prompt == null && !_finished) ...[
              if (_isHost || isCurrentPlayer) ...[
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _isHost
                        ? () => _choose('truth')
                        : () => _chooseFromPhone('truth'),
                    child: Text(strings.text('truthDare.truth')),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _isHost
                        ? () => _choose('dare')
                        : () => _chooseFromPhone('dare'),
                    child: Text(strings.text('truthDare.dare')),
                  ),
                ),
              ] else
                Text(strings.text('truthDare.networkWaitChoice'),
                    textAlign: TextAlign.center),
            ],
            if (_prompt != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        strings.text(_kind == 'truth'
                            ? 'truthDare.truth'
                            : 'truthDare.dare'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(_prompt!, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
              if (_isHost) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: _nextPlayer,
                    child: Text(strings.text('truthDare.nextPlayer')),
                  ),
                ),
              ],
            ],
            if (_finished)
              Text(strings.text('truthDare.networkFinished'),
                  textAlign: TextAlign.center),
            if (_isHost && !_finished) ...[
              const SizedBox(height: 20),
              SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed: _finishRound,
                  child: Text(strings.text('truthDare.finish')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
