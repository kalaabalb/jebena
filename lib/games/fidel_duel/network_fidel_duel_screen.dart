import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/game_transport.dart';
import 'models/question.dart';
import 'scoring.dart';

/// Host-authoritative own-phones version of the existing word quiz.
/// The host keeps the question data; clients receive only the four choices.
class NetworkFidelDuelScreen extends StatefulWidget {
  const NetworkFidelDuelScreen({
    required this.session,
    required this.questions,
    this.initialSnapshot,
    super.key,
  });

  final GameSession session;
  final List<QuestionData> questions;
  final Map<String, Object?>? initialSnapshot;

  @override
  State<NetworkFidelDuelScreen> createState() => _NetworkFidelDuelScreenState();
}

class _NetworkFidelDuelScreenState extends State<NetworkFidelDuelScreen> {
  static const _roundSeconds = 30;
  late final StreamSubscription<GameMessage> _messages;
  Timer? _timer;
  int _questionIndex = 0;
  int _secondsLeft = _roundSeconds;
  final List<int> _scores = [0, 0];
  final List<int> _answerCounts = [0, 0];
  final Map<int, int> _answersBySeat = {};
  final List<Set<String>> _acceptedByTeam = [<String>{}, <String>{}];
  List<String> _options = const [];
  String _phase = 'question';
  bool _localAnswered = false;
  bool _reported = false;

  bool get _isHost => widget.session.isHost;
  int get _localSeat => widget.session.localSeat;

  @override
  void initState() {
    super.initState();
    _messages = widget.session.messages.listen(_onMessage);
    if (_isHost) {
      if (widget.questions.length < 6) {
        throw ArgumentError('Fidel Word Duel needs six questions.');
      }
      _beginQuestion();
    } else {
      _readSnapshot(widget.initialSnapshot);
    }
  }

  void _onMessage(GameMessage message) {
    if (!mounted) return;
    if (message.type == 'state_snapshot') {
      final state = message.payload['state'];
      if (state is Map) _readSnapshot(Map<String, Object?>.from(state));
    } else if (_isHost && message.type == 'intent') {
      _acceptAnswer(message);
    }
  }

  void _readSnapshot(Map<String, Object?>? state) {
    if (state == null || state['game'] != 'fidel_duel') return;
    setState(() {
      _questionIndex = state['questionIndex'] as int? ?? 0;
      _secondsLeft = state['secondsLeft'] as int? ?? 0;
      _phase = state['phase'] as String? ?? 'question';
      _options = List<String>.from(state['options'] as List? ?? const []);
      final scores = state['scores'];
      if (scores is List && scores.length == 2) {
        _scores[0] = scores[0] as int;
        _scores[1] = scores[1] as int;
      }
      final answerCounts = state['answerCounts'];
      if (answerCounts is List && answerCounts.length == 2) {
        _answerCounts[0] = answerCounts[0] as int;
        _answerCounts[1] = answerCounts[1] as int;
      }
      final answeredSeats = state['answeredSeats'];
      _localAnswered = answeredSeats is List &&
          answeredSeats.cast<int>().contains(_localSeat);
    });
  }

  void _beginQuestion() {
    _timer?.cancel();
    _answersBySeat.clear();
    _acceptedByTeam[0].clear();
    _acceptedByTeam[1].clear();
    _answerCounts[0] = 0;
    _answerCounts[1] = 0;
    _localAnswered = false;
    _secondsLeft = _roundSeconds;
    _phase = 'question';
    _options = widget.questions[_questionIndex].answers.take(4).toList();
    _publish();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _phase != 'question') {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        _secondsLeft = 0;
        timer.cancel();
        _finishQuestion();
      } else {
        _secondsLeft--;
        _publish();
      }
      if (mounted) setState(() {});
    });
  }

  void _submitAnswer(int choice) {
    if (_phase != 'question' || _localAnswered || choice < 0 || choice >= 4) {
      return;
    }
    if (_isHost) {
      _acceptAnswer(GameMessage(
        type: 'intent',
        seat: 0,
        payload: {'action': 'answer', 'choice': choice},
      ));
    } else {
      setState(() => _localAnswered = true);
      widget.session.sendMessage(GameMessage(
        type: 'intent',
        payload: {'action': 'answer', 'choice': choice},
      ));
    }
  }

  void _acceptAnswer(GameMessage message) {
    final seat = message.seat;
    final choice = message.payload['choice'];
    if (_phase != 'question' ||
        message.payload['action'] != 'answer' ||
        seat == null ||
        seat < 0 ||
        seat >= widget.session.playerCount ||
        choice is! int ||
        choice < 0 ||
        choice >= _options.length ||
        _answersBySeat.containsKey(seat)) {
      return;
    }
    final player = seat < widget.session.playerNames.length
        ? widget.session.playerNames[seat]
        : null;
    final team =
        player != null && widget.session.teamTwoPlayers.contains(player)
            ? 1
            : 0;
    _answersBySeat[seat] = choice;
    _acceptedByTeam[team].add(_options[choice]);
    _answerCounts[team] = _acceptedByTeam[team].length;
    if (seat == _localSeat) _localAnswered = true;
    _publish();
    if (_answersBySeat.length >= widget.session.playerCount) {
      _finishQuestion();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _finishQuestion() {
    if (!_isHost || _phase != 'question') return;
    _timer?.cancel();
    for (var team = 0; team < 2; team++) {
      _scores[team] += calculateQuizScore(
        answeredCount: _acceptedByTeam[team].length,
        timerSeconds: _secondsLeft,
      );
    }
    if (_questionIndex == 5) {
      _phase = 'finished';
      _publish();
    } else {
      _questionIndex++;
      _beginQuestion();
    }
    if (mounted) setState(() {});
  }

  void _publish() {
    if (!_isHost) return;
    widget.session.publishSnapshot({
      'game': 'fidel_duel',
      'players': widget.session.playerNames,
      'teamOnePlayers': widget.session.teamOnePlayers,
      'teamTwoPlayers': widget.session.teamTwoPlayers,
      'questionIndex': _questionIndex,
      'secondsLeft': _secondsLeft,
      'scores': List<int>.of(_scores),
      'answerCounts': List<int>.of(_answerCounts),
      'phase': _phase,
      'options': List<String>.of(_options),
      'answeredSeats': _answersBySeat.keys.toList(),
    });
  }

  void _finishGame() {
    if (_reported) return;
    _reported = true;
    for (final player in widget.session.teamOnePlayers) {
      widget.session.reportScore(player, _scores[0]);
    }
    for (final player in widget.session.teamTwoPlayers) {
      widget.session.reportScore(player, _scores[1]);
    }
    widget.session.completeRound();
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_messages.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final team = widget.session.teamTwoPlayers.contains(
      _localSeat < widget.session.playerNames.length
          ? widget.session.playerNames[_localSeat]
          : '',
    )
        ? 1
        : 0;
    final teamOneName = strings.text('team.one');
    final teamTwoName = strings.text('team.two');
    final question = _isHost && _phase == 'question'
        ? widget.questions[_questionIndex]
        : null;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.fidelDuel'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              strings.text('fidel.networkQuestion', {
                'index': _questionIndex + 1,
                'total': 6,
              }),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text('$teamOneName: ${_scores[0]}'),
                Text('$teamTwoName: ${_scores[1]}'),
              ],
            ),
            const SizedBox(height: 20),
            if (_phase == 'question') ...[
              if (_isHost) ...[
                Text(
                  question?.word ?? '',
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(question?.question ?? '', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Text(
                  strings.text('fidel.networkTimer', {'seconds': _secondsLeft}),
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
              ] else
                Text(
                  strings.text('fidel.networkTeam', {
                    'team': team == 0 ? teamOneName : teamTwoName,
                  }),
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 20),
              for (var index = 0; index < _options.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: ValueKey('fidel-answer-$index'),
                      onPressed:
                          _localAnswered ? null : () => _submitAnswer(index),
                      child: Text(_options[index]),
                    ),
                  ),
                ),
              if (_localAnswered)
                Text(strings.text('fidel.networkWaiting'),
                    textAlign: TextAlign.center),
            ] else ...[
              Text(
                _scores[0] == _scores[1]
                    ? strings.text('fidel.networkDraw')
                    : strings.text('fidel.networkWinner', {
                        'team':
                            _scores[0] > _scores[1] ? teamOneName : teamTwoName,
                      }),
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (_isHost)
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: _finishGame,
                    child: Text(strings.text('fidel.networkFinish')),
                  ),
                )
              else
                Text(strings.text('network.waitHost'),
                    textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            Text(
              strings.text('fidel.networkTeam', {
                'team': team == 0 ? teamOneName : teamTwoName,
              }),
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            Text(
              strings.text('fidel.networkPoints', {
                'points': _answerCounts[team],
              }),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
