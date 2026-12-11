import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/jebena_mascot.dart';
import '../../app/app_theme.dart';
import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/game_session.dart';
import 'tap_duels_engine.dart';

class TapDuelsScreen extends StatefulWidget {
  const TapDuelsScreen({required this.session, this.random, super.key});
  final GameSession session;
  final Random? random;

  @override
  State<TapDuelsScreen> createState() => _TapDuelsScreenState();
}

class _TapDuelsScreenState extends State<TapDuelsScreen> {
  late final Random _random = widget.random ?? Random();
  TapDuelMode? _mode;
  TapDuelState? _game;
  Timer? _timer;
  Timer? _reactionDelayTimer;
  Timer? _reactionTimeoutTimer;
  int _seconds = 10;
  int _reactionRounds = 0;
  bool _running = false;
  bool _signal = false;
  int? _target;
  bool _targetScored = false;
  bool _reported = false;

  int get _players => widget.session.playerCount;
  String _name(int player, AppStrings strings) =>
      player < widget.session.playerNames.length
          ? widget.session.playerNames[player]
          : strings.text('players.name', {'index': player + 1});

  void _start(TapDuelMode mode) {
    _cancelTimers();
    _game = TapDuelState(playerCount: _players, mode: mode);
    _mode = mode;
    _seconds = mode == TapDuelMode.reaction ? 0 : 10;
    _reactionRounds = 0;
    _running = true;
    _signal = false;
    _target = null;
    _targetScored = false;
    setState(() {});
    if (mode == TapDuelMode.sprint) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_running) return;
        if (_seconds <= 1) {
          timer.cancel();
          _timer = null;
          setState(() => _seconds = 0);
          _finishDuel();
        } else {
          setState(() => _seconds--);
        }
      });
    } else if (mode == TapDuelMode.target) {
      _nextTarget();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || !_running) return;
        if (_seconds <= 1) {
          timer.cancel();
          _timer = null;
          setState(() => _seconds = 0);
          _finishDuel();
        } else {
          setState(() {
            _seconds--;
            _nextTarget();
          });
        }
      });
    }
  }

  void _nextTarget() {
    _target = _random.nextInt(_players);
    _targetScored = false;
    _game?.setTarget(_target!);
  }

  void _startReactionRound() {
    if (!_running || _reactionRounds >= 5) {
      _finishDuel();
      return;
    }
    _cancelReactionTimers();
    _game!.startReaction();
    setState(() => _signal = false);
    final delay = 700 + _random.nextInt(2300);
    _reactionDelayTimer = Timer(Duration(milliseconds: delay), () {
      _reactionDelayTimer = null;
      if (!mounted || !_running) return;
      setState(() => _signal = true);
      HapticFeedback.mediumImpact();
      _reactionTimeoutTimer =
          Timer(const Duration(seconds: 3), _missedReactionRound);
    });
  }

  void _missedReactionRound() {
    _reactionTimeoutTimer = null;
    if (!mounted || !_running) return;
    _reactionRounds++;
    if (_reactionRounds >= 5) {
      _finishDuel();
    } else {
      _startReactionRound();
    }
  }

  void _cancelReactionTimers() {
    _reactionDelayTimer?.cancel();
    _reactionDelayTimer = null;
    _reactionTimeoutTimer?.cancel();
    _reactionTimeoutTimer = null;
  }

  void _cancelTimers() {
    _timer?.cancel();
    _timer = null;
    _cancelReactionTimers();
  }

  void _tap(int player) {
    if (!_running || _game == null) return;
    if (_mode == TapDuelMode.reaction && !_signal) return;
    if (_mode == TapDuelMode.target && (player != _target || _targetScored)) {
      return;
    }
    _game!.tap(player);
    if (_mode == TapDuelMode.target) {
      _targetScored = true;
    }
    HapticFeedback.selectionClick();
    if (_mode == TapDuelMode.reaction && _game!.reactionWinner != null) {
      _cancelReactionTimers();
      _signal = false;
      _reactionRounds++;
      if (_reactionRounds >= 5) {
        _finishDuel();
      } else {
        _startReactionRound();
      }
    } else {
      setState(() {});
    }
  }

  void _finishDuel() {
    _cancelTimers();
    if (!_running) return;
    setState(() => _running = false);
  }

  void _finishSession() {
    if (_reported || _game == null) return;
    _reported = true;
    final strings = AppStrings.of(context);
    for (var player = 0; player < _players; player++) {
      widget.session.reportScore(_name(player, strings), _game!.scores[player]);
    }
    widget.session.completeRound();
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final mode = _mode;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.tapDuels'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              if (mode == null) ...[
                Text(strings.text('tap.choose'),
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                _modeButton(strings, TapDuelMode.sprint, 'tap.sprint',
                    'tap.sprintHelp'),
                _modeButton(strings, TapDuelMode.reaction, 'tap.reaction',
                    'tap.reactionHelp'),
                _modeButton(strings, TapDuelMode.target, 'tap.target',
                    'tap.targetHelp'),
              ] else ...[
                Text(_status(strings),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium),
                if (mode == TapDuelMode.reaction)
                  Text(strings.text('tap.round', {
                    'round': _reactionRounds >= 5 ? 5 : _reactionRounds + 1,
                  })),
                if (!_running)
                  JebenaMascot(
                    size: 76,
                    animate: !MotionSettings.reducedMotion.value,
                  ),
                if (_running && mode == TapDuelMode.sprint ||
                    _running && mode == TapDuelMode.target)
                  Text('$_seconds'),
                if (_running && mode == TapDuelMode.reaction && !_signal)
                  Text(strings.text('tap.wait')),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: _players == 2 ? 1 : 2,
                    childAspectRatio: _players == 2 ? 1.35 : 1.0,
                    padding: const EdgeInsets.all(4),
                    children: [
                      for (var player = 0; player < _players; player++)
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _target == player
                                  ? JebenaTheme.saffron
                                  : player.isEven
                                      ? JebenaTheme.terracotta
                                      : JebenaTheme.surface,
                              foregroundColor: JebenaTheme.cream,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24)),
                            ),
                            onPressed: _running ? () => _tap(player) : null,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(_name(player, strings),
                                    textAlign: TextAlign.center,
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 6),
                                Text('${_game?.scores[player] ?? 0}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!_running && !_reported) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: mode == TapDuelMode.reaction
                          ? () => _restart(mode)
                          : () => _start(mode),
                      child: Text(strings.text('tap.start')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: _finishSession,
                      child: Text(strings.text('act.finish')),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(
      AppStrings strings, TapDuelMode mode, String title, String help) {
    return Card(
      child: ListTile(
        title: Text(strings.text(title)),
        subtitle: Text(strings.text(help)),
        onTap: () {
          _restart(mode);
        },
      ),
    );
  }

  void _restart(TapDuelMode mode) {
    _start(mode);
    if (mode == TapDuelMode.reaction) _startReactionRound();
  }

  String _status(AppStrings strings) {
    if (!_running) {
      final scores = _game?.scores ?? [];
      if (scores.isEmpty) return '';
      final maxScore = scores.reduce(max);
      final winners = [
        for (var i = 0; i < scores.length; i++)
          if (scores[i] == maxScore) i
      ];
      return winners.length == 1
          ? strings
              .text('tap.winner', {'player': _name(winners.first, strings)})
          : strings.text('tap.draw');
    }
    if (_mode == TapDuelMode.reaction && _signal) return strings.text('tap.go');
    if (_mode == TapDuelMode.target && _target != null) {
      return _name(_target!, strings);
    }
    return strings
        .text(_mode == TapDuelMode.sprint ? 'tap.sprint' : 'tap.target');
  }
}
