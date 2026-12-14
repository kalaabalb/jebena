import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/game_transport.dart';
import 'models/question.dart';
import 'scoring.dart';

bool hasCompleteFidelNetworkSet(List<QuestionData> questions) =>
    questions.length >= 6;

int calculateNetworkFidelScore({
  required int answeredCount,
  required int secondsLeft,
}) =>
    answeredCount == 0
        ? 0
        : calculateQuizScore(
            answeredCount: answeredCount,
            timerSeconds: secondsLeft,
          );

bool networkFidelQuestionComplete({
  required Iterable<String> acceptedAnswers,
  required Set<String> teamOneAnswers,
  required Set<String> teamTwoAnswers,
}) {
  final allAnswers = acceptedAnswers.map(normalizeFidelAnswer).toSet();
  return allAnswers.isNotEmpty &&
      allAnswers.every(teamOneAnswers.contains) &&
      allAnswers.every(teamTwoAnswers.contains);
}

/// Host-authoritative own-phones version of Fidel Word Duel.
/// The accepted answer list stays on the host until answers are revealed.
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
  static const _maxSubmissionsPerSeat = 12;
  static const _maxAnswerLength = 40;

  late final StreamSubscription<GameMessage> _messages;
  final _answerController = TextEditingController();
  Timer? _timer;
  int _questionIndex = 0;
  int _secondsLeft = _roundSeconds;
  final List<int> _scores = [0, 0];
  final List<int> _answerCounts = [0, 0];
  final Map<int, int> _submissionsBySeat = {};
  final List<Set<String>> _acceptedByTeam = [<String>{}, <String>{}];
  String _questionWord = '';
  String _questionText = '';
  List<String> _revealedAnswers = const [];
  String _phase = 'question';
  bool _localFeedbackKnown = false;
  bool _localAnswerAccepted = false;
  int _localSubmissionCount = 0;
  int _lastSnapshotQuestionIndex = -1;
  bool _reported = false;

  bool get _isHost => widget.session.isHost;
  int get _localSeat => widget.session.localSeat;
  QuestionData get _currentQuestion => widget.questions[_questionIndex];

  @override
  void initState() {
    super.initState();
    _messages = widget.session.messages.listen(_onMessage);
    if (_isHost) {
      if (!hasCompleteFidelNetworkSet(widget.questions)) {
        throw ArgumentError('Fidel Word Duel needs six questions.');
      }
      _beginQuestion();
    } else {
      _readSnapshot(widget.initialSnapshot);
    }
  }

  void _onMessage(GameMessage message) {
    if (!mounted) return;
    if (_isHost && message.type == 'intent') {
      _acceptAnswer(message);
    } else if (!_isHost && message.type == 'answer_result') {
      if (message.payload['questionIndex'] != _questionIndex) return;
      setState(() {
        _localFeedbackKnown = true;
        _localAnswerAccepted = message.payload['accepted'] == true;
      });
    } else if (message.type == 'state_snapshot') {
      final state = message.payload['state'];
      if (state is Map) _readSnapshot(Map<String, Object?>.from(state));
    }
  }

  void _readSnapshot(Map<String, Object?>? state) {
    if (state == null || state['game'] != 'fidel_duel') return;
    final questionIndex = state['questionIndex'] as int? ?? 0;
    if (questionIndex != _lastSnapshotQuestionIndex) {
      _lastSnapshotQuestionIndex = questionIndex;
      _localSubmissionCount = 0;
      _localFeedbackKnown = false;
      _localAnswerAccepted = false;
      _answerController.clear();
    }
    setState(() {
      _questionIndex = questionIndex;
      _secondsLeft = state['secondsLeft'] as int? ?? 0;
      _phase = state['phase'] as String? ?? 'question';
      _questionWord = state['questionWord'] as String? ?? '';
      _questionText = state['questionText'] as String? ?? '';
      _revealedAnswers = List<String>.from(
        state['acceptedAnswers'] as List? ?? const [],
      );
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
    });
  }

  void _beginQuestion() {
    _timer?.cancel();
    _submissionsBySeat.clear();
    _acceptedByTeam[0].clear();
    _acceptedByTeam[1].clear();
    _answerCounts[0] = 0;
    _answerCounts[1] = 0;
    _localFeedbackKnown = false;
    _localAnswerAccepted = false;
    _localSubmissionCount = 0;
    _revealedAnswers = const [];
    _questionWord = _currentQuestion.word;
    _questionText = _currentQuestion.question;
    _secondsLeft = _roundSeconds;
    _phase = 'question';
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

  void _submitAnswer() {
    final answer = _answerController.text.trim();
    if (_phase != 'question' ||
        answer.isEmpty ||
        answer.length > _maxAnswerLength ||
        _localSubmissionCount >= _maxSubmissionsPerSeat) {
      return;
    }
    _answerController.clear();
    _localSubmissionCount++;
    _localFeedbackKnown = false;
    if (_isHost) {
      _acceptAnswer(GameMessage(
        type: 'intent',
        seat: _localSeat,
        payload: {'action': 'answer', 'text': answer},
      ));
    } else {
      setState(() {});
      widget.session.sendMessage(GameMessage(
        type: 'intent',
        payload: {'action': 'answer', 'text': answer},
      ));
    }
  }

  void _acceptAnswer(GameMessage message) {
    final seat = message.seat;
    final text = message.payload['text'];
    if (message.payload['action'] != 'answer' ||
        seat == null ||
        seat < 0 ||
        seat >= widget.session.playerCount ||
        text is! String) {
      return;
    }
    if (_phase != 'question') {
      _sendAnswerResult(seat, false, _questionIndex);
      return;
    }
    final count = _submissionsBySeat[seat] ?? 0;
    if (count >= _maxSubmissionsPerSeat || text.length > _maxAnswerLength) {
      _sendAnswerResult(seat, false, _questionIndex);
      return;
    }
    _submissionsBySeat[seat] = count + 1;
    final normalized = normalizeFidelAnswer(text);
    final correct = normalized.isNotEmpty &&
        _currentQuestion.answers.map(normalizeFidelAnswer).contains(normalized);
    if (correct) {
      final team = _teamForSeat(seat);
      _acceptedByTeam[team].add(normalized);
      _answerCounts[team] = _acceptedByTeam[team].length;
    }
    if (seat == _localSeat) {
      _localFeedbackKnown = true;
      _localAnswerAccepted = correct;
    } else {
      _sendAnswerResult(seat, correct, _questionIndex);
    }
    if (_allTeamsFoundEveryAnswer()) {
      _finishQuestion();
      return;
    }
    _publish();
    if (mounted) setState(() {});
  }

  void _sendAnswerResult(int seat, bool accepted, int questionIndex) {
    widget.session.sendToSeat(
      seat,
      GameMessage(
        type: 'answer_result',
        payload: {'accepted': accepted, 'questionIndex': questionIndex},
      ),
    );
  }

  int _teamForSeat(int seat) =>
      widget.session.teamTwoSeats.contains(seat) ? 1 : 0;

  bool _allTeamsFoundEveryAnswer() => networkFidelQuestionComplete(
        acceptedAnswers: _currentQuestion.answers,
        teamOneAnswers: _acceptedByTeam[0],
        teamTwoAnswers: _acceptedByTeam[1],
      );

  void _finishQuestion() {
    if (!_isHost || _phase != 'question') return;
    _timer?.cancel();
    for (var team = 0; team < 2; team++) {
      _scores[team] += calculateNetworkFidelScore(
        answeredCount: _acceptedByTeam[team].length,
        secondsLeft: _secondsLeft,
      );
    }
    _phase = 'reveal';
    _revealedAnswers = List<String>.unmodifiable(_currentQuestion.answers);
    _publish();
    if (mounted) setState(() {});
  }

  void _next() {
    if (!_isHost) return;
    if (_phase == 'question') {
      _finishQuestion();
      return;
    }
    if (_phase == 'reveal') {
      if (_questionIndex == 5) {
        setState(() => _phase = 'finished');
        _publish();
      } else {
        _questionIndex++;
        _beginQuestion();
        if (mounted) setState(() {});
      }
    }
  }

  void _publish() {
    if (!_isHost) return;
    widget.session.publishSnapshot({
      'game': 'fidel_duel',
      'players': widget.session.playerNames,
      'teamOnePlayers': widget.session.teamOnePlayers,
      'teamTwoPlayers': widget.session.teamTwoPlayers,
      'teamOneSeats': widget.session.teamOneSeats,
      'teamTwoSeats': widget.session.teamTwoSeats,
      'questionIndex': _questionIndex,
      'questionWord': _questionWord,
      'questionText': _questionText,
      'secondsLeft': _secondsLeft,
      'scores': List<int>.of(_scores),
      'answerCounts': List<int>.of(_answerCounts),
      'phase': _phase,
      if (_phase == 'reveal') 'acceptedAnswers': _revealedAnswers,
    });
  }

  void _finishGame() {
    if (_reported) return;
    _reported = true;
    for (var seat = 0; seat < widget.session.playerNames.length; seat++) {
      final team = _teamForSeat(seat);
      widget.session.reportScore(
        widget.session.playerNames[seat],
        _scores[team],
      );
    }
    widget.session.completeRound();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answerController.dispose();
    unawaited(_messages.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final team = _teamForSeat(_localSeat);
    final teamOneName = strings.text('team.one');
    final teamTwoName = strings.text('team.two');
    final current = _isHost ? _currentQuestion : null;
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
              Text(
                _isHost ? current!.word : _questionWord,
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _isHost ? current!.question : _questionText,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                strings.text('fidel.networkTimer', {'seconds': _secondsLeft}),
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                key: const ValueKey('fidel-answer-field'),
                controller: _answerController,
                maxLength: _maxAnswerLength,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitAnswer(),
                decoration: InputDecoration(
                  labelText: strings.text('fidel.networkAnswerLabel'),
                ),
              ),
              SizedBox(
                height: 52,
                child: FilledButton(
                  key: const ValueKey('fidel-add-answer'),
                  onPressed: _localSubmissionCount >= _maxSubmissionsPerSeat
                      ? null
                      : _submitAnswer,
                  child: Text(strings.text('fidel.networkAdd')),
                ),
              ),
              Text(
                strings.text('fidel.networkSubmissionCount', {
                  'count': _localSubmissionCount,
                  'max': _maxSubmissionsPerSeat,
                }),
                textAlign: TextAlign.center,
              ),
              if (_localFeedbackKnown)
                Text(
                  strings.text(_localAnswerAccepted
                      ? 'fidel.networkAccepted'
                      : 'fidel.networkNotAccepted'),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 12),
              if (_isHost)
                SizedBox(
                  height: 52,
                  child: OutlinedButton(
                    key: const ValueKey('fidel-next'),
                    onPressed: _next,
                    child: Text(strings.text('fidel.networkNext')),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                strings.text('fidel.networkTeamCount', {
                  'teamOne': teamOneName,
                  'countOne': _answerCounts[0],
                  'teamTwo': teamTwoName,
                  'countTwo': _answerCounts[1],
                }),
                textAlign: TextAlign.center,
              ),
            ] else if (_phase == 'reveal') ...[
              Text(
                _isHost ? current!.word : _questionWord,
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _isHost ? current!.question : _questionText,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(strings.text('fidel.networkReveal'),
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              for (final answer in _revealedAnswers)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(answer, textAlign: TextAlign.center),
                ),
              if (_isHost)
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('fidel-next'),
                    onPressed: _next,
                    child: Text(strings.text('fidel.networkNext')),
                  ),
                )
              else
                Text(strings.text('network.waitHost'),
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
          ],
        ),
      ),
    );
  }
}

String normalizeFidelAnswer(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
