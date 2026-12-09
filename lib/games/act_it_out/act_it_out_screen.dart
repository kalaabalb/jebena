import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/content_selection.dart';
import '../../core/game_session.dart';

class ActItOutScreen extends StatefulWidget {
  const ActItOutScreen({required this.session, super.key});
  final GameSession session;
  @override
  State<ActItOutScreen> createState() => _ActItOutScreenState();
}

class _ActItOutScreenState extends State<ActItOutScreen> {
  late final Future<List<String>> _words = _loadWords();
  final _random = Random();
  final _score = ActItOutScore();
  StreamSubscription<AccelerometerEvent>? _sensor;
  Timer? _timer;
  List<String> _deck = [];
  String? _word;
  int _seconds = 60;
  bool _active = false;
  bool _reported = false;
  bool _armed = true;
  double? _neutralY;
  int _sampleCount = 0;
  double _baselineTotal = 0;

  Future<List<String>> _loadWords() async {
    final language =
        Localizations.localeOf(context).languageCode == 'en' ? 'en' : 'am';
    final source =
        await rootBundle.loadString('assets/content/act_it_out/$language.json');
    return List<String>.from(
        (jsonDecode(source) as Map<String, dynamic>)['words'] as List);
  }

  void _start(List<String> words) {
    if (_active) return;
    _deck = List.of(words)..shuffle(_random);
    _word = _deck.removeLast();
    _seconds = 60;
    _score.correct = 0;
    setState(() => _active = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_seconds <= 1) {
        timer.cancel();
        setState(() => _seconds = 0);
        _finish();
      } else {
        setState(() => _seconds--);
      }
    });
    try {
      _sensor =
          accelerometerEventStream().listen(_onSensor, onError: (Object _) {});
    } catch (_) {
      // The on-screen buttons are always available as a sensor fallback.
    }
  }

  void _onSensor(AccelerometerEvent event) {
    _sampleCount++;
    _baselineTotal += event.y;
    if (_sampleCount < 8) return;
    _neutralY ??= _baselineTotal / _sampleCount;
    final delta = event.y - _neutralY!;
    if (!_armed && delta.abs() < 1.2) _armed = true;
    if (!_armed || delta.abs() < 3.0) return;
    _armed = false;
    if (delta > 0) {
      _advance(correct: true);
    } else {
      _advance(correct: false);
    }
  }

  void _advance({required bool correct}) {
    if (!_active) return;
    if (correct) _score.markCorrect();
    if (_deck.isEmpty) {
      _deck = List.of(_wordsCache)..shuffle(_random);
    }
    final next = _deck.removeLast();
    setState(() => _word = next);
  }

  List<String> _wordsCache = [];

  void _finish() {
    if (_reported) return;
    _reported = true;
    _active = false;
    _timer?.cancel();
    _sensor?.cancel();
    final names = widget.session.playerNames;
    for (var player = 0; player < widget.session.playerCount; player++) {
      widget.session.reportScore(
        player < names.length
            ? names[player]
            : AppStrings.of(context)
                .text('players.name', {'index': player + 1}),
        player == 0 ? _score.correct : 0,
      );
    }
    widget.session.completeRound();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sensor?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final animation = MotionSettings.reducedMotion.value
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.actItOut'))),
      body: SafeArea(
        child: FutureBuilder<List<String>>(
          future: _words,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            _wordsCache = snapshot.data!;
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(strings.text('act.tiltHint'),
                      textAlign: TextAlign.center),
                  const Spacer(),
                  if (_active) ...[
                    Text('$_seconds',
                        style: Theme.of(context).textTheme.displayMedium),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: animation,
                      child: Text(_word ?? '',
                          key: ValueKey(_word),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineLarge),
                    ),
                    const SizedBox(height: 16),
                    Text(strings.text('act.score', {'score': _score.correct})),
                    const Spacer(),
                    Row(children: [
                      Expanded(
                          child: SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: () => _advance(correct: false),
                                child: Text(strings.text('act.skip')),
                              ))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: () => _advance(correct: true),
                                child: Text(strings.text('act.correct')),
                              ))),
                    ]),
                  ] else ...[
                    Text(strings.text('act.summary'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed:
                            _reported ? null : () => _start(snapshot.data!),
                        child: Text(strings.text('act.start')),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton(
                        onPressed: _reported ? null : _finish,
                        child: Text(strings.text('act.finish')),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
