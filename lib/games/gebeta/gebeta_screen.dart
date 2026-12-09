import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_theme.dart';
import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/game_session.dart';
import 'gebeta_engine.dart';

class GebetaScreen extends StatefulWidget {
  const GebetaScreen({required this.session, super.key});

  final GameSession session;

  @override
  State<GebetaScreen> createState() => _GebetaScreenState();
}

class _GebetaScreenState extends State<GebetaScreen> {
  late GebetaState _state = GebetaState.initial();
  bool _busy = false;
  bool _reported = false;
  int? _movingSeedPit;

  bool get _againstComputer => widget.session.playerCount == 1;

  String _playerName(int player, AppStrings strings) {
    if (_againstComputer && player == 1) return strings.text('gebeta.computer');
    if (player < widget.session.playerNames.length) {
      return widget.session.playerNames[player];
    }
    return strings.text('gebeta.player', {'index': player + 1});
  }

  Future<void> _play(int pit) async {
    if (_busy ||
        _state.isComplete ||
        (_againstComputer && _state.currentPlayer == 1)) {
      return;
    }
    setState(() => _busy = true);
    final result = _state.playPit(pit);
    await _animateMove(result);
    if (_state.isComplete) {
      _reportResults();
      return;
    }
    if (_againstComputer && _state.currentPlayer == 1) {
      final reducedMotion = MotionSettings.reducedMotion.value;
      await Future<void>.delayed(
        reducedMotion ? Duration.zero : const Duration(milliseconds: 500),
      );
      if (!mounted || _state.isComplete) return;
      final pit = List<int>.generate(6, (index) => index + 6)
          .firstWhere((index) => _state.pits[index] > 0);
      final computerMove = _state.playPit(pit);
      await _animateMove(computerMove);
      if (_state.isComplete) _reportResults();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _animateMove(GebetaMoveResult move) async {
    final reducedMotion = MotionSettings.reducedMotion.value;
    if (!reducedMotion) {
      for (var index = 0; index < move.sowFrames.length; index++) {
        if (!mounted) return;
        setState(() {
          _state = move.sowFrames[index];
          _movingSeedPit = move.sowPath[index];
        });
        await Future<void>.delayed(const Duration(milliseconds: 90));
      }
    }
    if (!mounted) return;
    setState(() {
      _state = move.state;
      _movingSeedPit = null;
    });
    if (move.captured) HapticFeedback.mediumImpact();
  }

  void _reportResults() {
    if (_reported) return;
    _reported = true;
    widget.session.reportScore(
      _playerName(0, AppStrings.of(context)),
      _state.captured[0],
    );
    if (!_againstComputer) {
      widget.session.reportScore(
        _playerName(1, AppStrings.of(context)),
        _state.captured[1],
      );
    }
    widget.session.completeRound();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final animationDuration = MotionSettings.reducedMotion.value
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final nextPlayer = _state.currentPlayer;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.gebeta'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                strings.text('gebeta.turn',
                    {'player': _playerName(nextPlayer, strings)}),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text(strings
                      .text('gebeta.captured', {'score': _state.captured[1]})),
                  Text(strings
                      .text('gebeta.captured', {'score': _state.captured[0]})),
                ],
              ),
              const Spacer(),
              _buildRow(
                pits: [11, 10, 9, 8, 7, 6],
                player: 1,
                duration: animationDuration,
              ),
              const SizedBox(height: 14),
              _buildRow(
                pits: [0, 1, 2, 3, 4, 5],
                player: 0,
                duration: animationDuration,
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
                ),
              const SizedBox(height: 12),
              Text(strings.text('gebeta.hint'), textAlign: TextAlign.center),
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
                label: AppStrings.of(context).text('gebeta.pit', {
                  'player': player + 1,
                  'pit': pit < 6 ? pit + 1 : pit - 5,
                  'seeds': _state.pits[pit],
                }),
                child: InkWell(
                  onTap: !_state.isComplete &&
                          !_busy &&
                          _state.currentPlayer == player &&
                          !(_againstComputer && player == 1)
                      ? () => _play(pit)
                      : null,
                  borderRadius: BorderRadius.circular(30),
                  child: AnimatedContainer(
                    duration: duration,
                    width: 48,
                    height: 64,
                    decoration: BoxDecoration(
                      color: pit == _movingSeedPit
                          ? JebenaTheme.saffron
                          : _state.currentPlayer == player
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
