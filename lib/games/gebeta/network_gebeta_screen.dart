import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_theme.dart';
import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/game_session.dart';
import '../../core/game_transport.dart';
import 'gebeta_engine.dart';

class NetworkGebetaScreen extends StatefulWidget {
  const NetworkGebetaScreen({
    required this.session,
    this.initialSnapshot,
    super.key,
  });

  final GameSession session;
  final Map<String, Object?>? initialSnapshot;

  @override
  State<NetworkGebetaScreen> createState() => _NetworkGebetaScreenState();
}

class _NetworkGebetaScreenState extends State<NetworkGebetaScreen> {
  late GebetaState _state = _readState(widget.initialSnapshot) ??
      (widget.session.isHost ? GebetaState.initial() : GebetaState.initial());
  late final StreamSubscription<GameMessage> _messages;
  bool _busy = false;
  bool _reported = false;

  bool get _isHost => widget.session.isHost;
  int get _localSeat => widget.session.localSeat;

  String _playerName(int player, AppStrings strings) =>
      player < widget.session.playerNames.length
          ? widget.session.playerNames[player]
          : strings.text('gebeta.player', {'index': player + 1});

  @override
  void initState() {
    super.initState();
    _messages = widget.session.messages.listen(_onMessage);
    if (_isHost) _publishState();
  }

  void _onMessage(GameMessage message) {
    if (!mounted) return;
    if (message.type == 'state_snapshot') {
      final value = message.payload['state'];
      if (value is Map) {
        final state = _readState(Map<String, Object?>.from(value));
        if (state != null) {
          setState(() => _state = state);
        }
      }
      return;
    }
    if (_isHost && message.type == 'intent') _acceptMove(message);
  }

  void _acceptMove(GameMessage message) {
    final seat = message.seat;
    final pit = message.payload['pit'];
    if (message.payload['action'] != 'move' ||
        seat != 1 ||
        _state.currentPlayer != seat ||
        pit is! int ||
        pit < 6 ||
        pit > 11) {
      return;
    }
    _applyMove(pit);
  }

  void _tapPit(int pit) {
    if (_busy ||
        _state.isComplete ||
        _state.currentPlayer != _localSeat ||
        !_ownsPit(_localSeat, pit) ||
        _state.pits[pit] == 0) {
      return;
    }
    if (_isHost) {
      _applyMove(pit);
    } else {
      widget.session.sendMessage(GameMessage(
        type: 'intent',
        payload: {'action': 'move', 'pit': pit},
      ));
    }
  }

  void _applyMove(int pit) {
    if (!_isHost || _busy || _state.isComplete) return;
    if (!_ownsPit(_state.currentPlayer, pit) || _state.pits[pit] == 0) return;
    late final GebetaMoveResult result;
    try {
      result = _state.playPit(pit);
    } on ArgumentError {
      return;
    }
    setState(() {
      _busy = true;
      _state = result.state;
    });
    _publishState();
    if (result.captured) HapticFeedback.mediumImpact();
    setState(() => _busy = false);
    if (_state.isComplete) _reportResults();
  }

  void _publishState() {
    widget.session.publishSnapshot({
      'game': 'gebeta',
      'players': widget.session.playerNames,
      'pits': List<int>.of(_state.pits),
      'captured': List<int>.of(_state.captured),
      'currentPlayer': _state.currentPlayer,
      'isComplete': _state.isComplete,
    });
  }

  GebetaState? _readState(Map<String, Object?>? snapshot) {
    if (snapshot == null || snapshot['game'] != 'gebeta') return null;
    final pits = snapshot['pits'];
    final captured = snapshot['captured'];
    final currentPlayer = snapshot['currentPlayer'];
    if (pits is! List || captured is! List || currentPlayer is! int) {
      return null;
    }
    try {
      return GebetaState.fromPosition(
        pits: List<int>.from(pits),
        captured: List<int>.from(captured),
        currentPlayer: currentPlayer,
      );
    } on ArgumentError {
      return null;
    }
  }

  void _reportResults() {
    if (_reported) return;
    _reported = true;
    final strings = AppStrings.of(context);
    for (var player = 0; player < 2; player++) {
      widget.session.reportScore(
        _playerName(player, strings),
        _state.captured[player],
      );
    }
    widget.session.completeRound();
  }

  static bool _ownsPit(int player, int pit) =>
      player == 0 ? pit >= 0 && pit < 6 : pit >= 6 && pit < 12;

  @override
  void dispose() {
    unawaited(_messages.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final reducedMotion = MotionSettings.reducedMotion.value;
    final duration = reducedMotion || !_busy
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final current = _state.currentPlayer;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.gebeta'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                _state.isComplete
                    ? strings.text('gebeta.finished')
                    : strings.text('gebeta.turn', {
                        'player': _playerName(current, strings),
                      }),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text(strings.text('gebeta.captured', {
                    'score': _state.captured[1],
                  })),
                  Text(strings.text('gebeta.captured', {
                    'score': _state.captured[0],
                  })),
                ],
              ),
              const Spacer(),
              _buildRow(
                pits: [11, 10, 9, 8, 7, 6],
                player: 1,
                duration: duration,
                strings: strings,
              ),
              const SizedBox(height: 14),
              _buildRow(
                pits: [0, 1, 2, 3, 4, 5],
                player: 0,
                duration: duration,
                strings: strings,
              ),
              const Spacer(),
              if (_state.isComplete)
                Text(
                  _state.captured[0] == _state.captured[1]
                      ? strings.text('gebeta.draw')
                      : strings.text('gebeta.winner', {
                          'player': _playerName(
                            _state.captured[0] > _state.captured[1] ? 0 : 1,
                            strings,
                          ),
                        }),
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                )
              else
                Text(strings.text('gebeta.networkHint'),
                    textAlign: TextAlign.center),
              if (!_isHost && _state.isComplete) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context)
                        .popUntil((route) => route.isFirst),
                    child: Text(strings.text('common.back')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required List<int> pits,
    required int player,
    required Duration duration,
    required AppStrings strings,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final pit in pits)
            Padding(
              padding: const EdgeInsets.all(3),
              child: Semantics(
                button: true,
                label: strings.text('gebeta.pit', {
                  'player': player + 1,
                  'pit': pit < 6 ? pit + 1 : pit - 5,
                  'seeds': _state.pits[pit],
                }),
                child: InkWell(
                  key: ValueKey('gebeta-pit-$pit'),
                  onTap: !_state.isComplete &&
                          !_busy &&
                          _localSeat == player &&
                          _state.currentPlayer == player &&
                          _state.pits[pit] > 0
                      ? () => _tapPit(pit)
                      : null,
                  borderRadius: BorderRadius.circular(30),
                  child: AnimatedContainer(
                    duration: duration,
                    width: 48,
                    height: 64,
                    decoration: BoxDecoration(
                      color: _state.currentPlayer == player
                          ? JebenaTheme.terracotta
                          : JebenaTheme.surface,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: JebenaTheme.saffron, width: 2),
                    ),
                    child: Center(
                      child: Text(
                        '${_state.pits[pit]}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
