import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/content_selection.dart';
import '../../core/game_session.dart';
import '../../core/game_transport.dart';
import '../../core/storage.dart';

class NetworkSpyScreen extends StatefulWidget {
  const NetworkSpyScreen({
    required this.session,
    this.initialPublicState,
    this.initialPrivateState,
    super.key,
  });

  final GameSession session;
  final Map<String, Object?>? initialPublicState;
  final Map<String, Object?>? initialPrivateState;

  @override
  State<NetworkSpyScreen> createState() => _NetworkSpyScreenState();
}

class _NetworkSpyScreenState extends State<NetworkSpyScreen> {
  late final StreamSubscription<GameMessage> _messages;
  Map<String, Object?> _publicState = const {};
  Map<String, Object?> _privateState = const {};
  final Map<int, int> _votes = {};
  Map<int, Map<String, Object?>> _privateBySeat = const {};
  int? _selectedVote;
  bool _privateShown = false;
  bool _resultShown = false;
  bool _voteSubmitted = false;
  bool _dealStarted = false;
  bool _reported = false;

  bool get _isHost => widget.session.isHost;
  List<String> get _players => List<String>.from(
        _publicState['players'] as List? ?? widget.session.playerNames,
      );
  String _name(int seat) => seat >= 0 && seat < _players.length
      ? _players[seat]
      : AppStrings.of(context).text('players.name', {'index': seat + 1});

  @override
  void initState() {
    super.initState();
    _publicState = widget.initialPublicState ?? const {};
    _privateState = widget.initialPrivateState ?? const {};
    _messages = widget.session.messages.listen(_onMessage);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isHost && !_dealStarted) {
      _dealStarted = true;
      unawaited(_dealRound());
    }
  }

  Future<void> _dealRound() async {
    try {
      final strings = AppStrings.of(context);
      final language =
          Localizations.localeOf(context).languageCode == 'en' ? 'en' : 'am';
      final source =
          await rootBundle.loadString('assets/content/spy/$language.json');
      final json = jsonDecode(source) as Map<String, dynamic>;
      final categories = (json['categories'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, List<String>.from(value as List)),
      );
      final labels = Map<String, String>.from(
        (json['labels'] as Map<String, dynamic>? ?? const {})
            .map((key, value) => MapEntry(key, '$value')),
      );
      final previousWord =
          await const JebenaStorage().readString('spy.lastWord');
      final round = SpyRound.deal(
        categories: categories,
        playerCount: widget.session.playerCount,
        random: Random(),
        previousWord: previousWord,
      );
      await const JebenaStorage().writeString('spy.lastWord', round.word);
      final category = labels[round.category] ??
          strings.text('spy.categoryName.${round.category}');
      final privateBySeat = <int, Map<String, Object?>>{
        for (var seat = 1; seat < _players.length; seat++)
          seat: _privateFor(round.spy, seat, round.word, category),
      };
      if (!mounted) return;
      setState(() {
        _privateState = _privateFor(round.spy, 0, round.word, category);
        _privateBySeat = privateBySeat;
        _publicState = {
          'game': 'spy',
          'phase': 'private',
          'players': widget.session.playerNames,
          'category': category,
          'voteCount': 0,
        };
      });
      _publish();
    } catch (error) {
      if (mounted) {
        setState(() => _publicState = {'phase': 'error', 'error': '$error'});
      }
    }
  }

  Map<String, Object?> _privateFor(
    int spy,
    int seat,
    String word,
    String category,
  ) =>
      {
        'isSpy': seat == spy,
        if (seat != spy) 'word': word,
        'category': category,
      };

  void _publish() {
    widget.session.publishSnapshot(
      {..._publicState, 'voteCount': _votes.length},
      privateBySeat: _privateBySeat,
    );
  }

  void _onMessage(GameMessage message) {
    if (!mounted) return;
    if (message.type == 'state_snapshot') {
      final value = message.payload['state'];
      if (value is Map) {
        setState(() => _publicState = Map<String, Object?>.from(value));
      }
      return;
    }
    if (message.type == 'private_state_snapshot') {
      final value = message.payload['state'];
      if (value is Map) {
        setState(() => _privateState = Map<String, Object?>.from(value));
      }
      return;
    }
    if (_isHost && message.type == 'intent') {
      _acceptVote(message);
    }
  }

  void _acceptVote(GameMessage message) {
    final seat = message.seat;
    final target = message.payload['targetSeat'];
    if (_publicState['phase'] != 'vote' ||
        message.payload['action'] != 'spy_vote' ||
        seat == null ||
        seat < 1 ||
        seat >= _players.length ||
        target is! int ||
        target < 0 ||
        target >= _players.length) {
      return;
    }
    _votes[seat] = target;
    _publish();
    if (mounted) setState(() {});
  }

  void _setPhase(String phase) {
    setState(() => _publicState = {..._publicState, 'phase': phase});
    _publish();
  }

  void _submitVote() {
    final target = _selectedVote;
    if (target == null) return;
    if (_isHost) {
      _votes[0] = target;
      _publish();
    } else {
      widget.session.sendMessage(GameMessage(
        type: 'intent',
        payload: {'action': 'spy_vote', 'targetSeat': target},
      ));
      setState(() => _voteSubmitted = true);
    }
  }

  void _reveal() {
    final spySeat = _privateBySeat.entries
        .where((entry) => entry.value['isSpy'] == true)
        .map((entry) => entry.key)
        .firstWhere((seat) => seat > 0, orElse: () => -1);
    final hostIsSpy = _privateState['isSpy'] == true;
    final foundSpy = hostIsSpy ? 0 : spySeat;
    final word = hostIsSpy
        ? _privateBySeat.values
            .where((state) => state['word'] is String)
            .map((state) => state['word']! as String)
            .firstOrNull
        : _privateState['word'] as String?;
    final fullWord = word ??
        _privateBySeat.values
            .where((state) => state['word'] is String)
            .map((state) => state['word']! as String)
            .firstOrNull ??
        '';
    setState(() {
      _publicState = {
        ..._publicState,
        'phase': 'reveal',
        'spySeat': foundSpy,
        'word': fullWord,
        'votes': {
          for (final entry in _votes.entries) entry.key.toString(): entry.value,
        },
      };
    });
    _publish();
  }

  void _finish() {
    if (!_isHost) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    if (_reported) return;
    _reported = true;
    for (final player in _players) {
      widget.session.reportScore(player, 0);
    }
    widget.session.completeRound();
  }

  @override
  void dispose() {
    unawaited(_messages.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final phase = _publicState['phase'];
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.spy'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (phase == null ||
                      phase == 'private' && _privateState.isEmpty)
                    Center(child: Text(strings.text('spy.loading')))
                  else if (phase == 'error')
                    Text(strings.text('spy.error', {
                      'details': _publicState['error'] ?? '',
                    }))
                  else if (phase == 'private')
                    ..._privatePhase(strings)
                  else if (phase == 'clue')
                    ..._cluePhase(strings)
                  else if (phase == 'vote')
                    ..._votePhase(strings)
                  else if (phase == 'reveal')
                    ..._revealPhase(strings)
                  else
                    Text(strings.text('spy.loading')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _privatePhase(AppStrings strings) => [
        Text(strings.text('spy.privateNote'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        if (_privateShown)
          Text(
            _privateState['isSpy'] == true
                ? strings.text('spy.spyRole')
                : '${strings.text('spy.word', {
                        'word': _privateState['word'] ?? ''
                      })}\n${strings.text('spy.category', {
                        'category': _privateState['category'] ?? ''
                      })}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: () => setState(() => _privateShown = !_privateShown),
            child:
                Text(strings.text(_privateShown ? 'spy.hide' : 'spy.reveal')),
          ),
        ),
        if (_isHost) ...[
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _setPhase('clue'),
            child: Text(strings.text('spy.startClue')),
          ),
        ] else ...[
          const SizedBox(height: 16),
          Text(strings.text('network.waitHost'), textAlign: TextAlign.center),
        ],
      ];

  List<Widget> _cluePhase(AppStrings strings) => [
        Text(strings.text('spy.clueRound'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall),
        if (_isHost) ...[
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _setPhase('vote'),
            child: Text(strings.text('spy.startVote')),
          ),
        ],
      ];

  List<Widget> _votePhase(AppStrings strings) {
    final playerCount = _players.length;
    return [
      Text(strings.text('spy.vote'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      if (_isHost)
        Text(
            strings.text('spy.voteProgress', {
              'votes': _votes.length,
              'players': playerCount,
            }),
            textAlign: TextAlign.center)
      else if (_voteSubmitted)
        Text(strings.text('spy.voteSent'), textAlign: TextAlign.center),
      const SizedBox(height: 12),
      if (_isHost || !_voteSubmitted) ...[
        for (var seat = 0; seat < playerCount; seat++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: () => setState(() => _selectedVote = seat),
                child: Text(
                  '${_selectedVote == seat ? '● ' : ''}${_name(seat)}',
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _selectedVote == null ? null : _submitVote,
          child: Text(strings.text('spy.submitVote')),
        ),
      ],
      if (_isHost) ...[
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _votes.length == playerCount ? _reveal : null,
          child: Text(strings.text('spy.revealRound')),
        ),
      ],
    ];
  }

  List<Widget> _revealPhase(AppStrings strings) {
    final spySeat = _publicState['spySeat'] as int? ?? -1;
    final votes = _publicState['votes'];
    final voteMap = votes is Map ? votes : const {};
    final voteCounts = <int, int>{};
    for (final value in voteMap.values) {
      final target = value is int ? value : int.tryParse('$value');
      if (target != null) {
        voteCounts.update(target, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final motion = MotionSettings.reducedMotion.value;
    return [
      AnimatedRotation(
        turns: motion || _resultShown ? 0 : .5,
        duration: motion ? Duration.zero : const Duration(milliseconds: 450),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _resultShown
                ? Column(
                    children: [
                      Text(
                          strings
                              .text('spy.spyWas', {'player': _name(spySeat)}),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text(
                          strings.text('spy.wordWas', {
                            'word': _publicState['word'] ?? '',
                          }),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      for (var seat = 0; seat < _players.length; seat++)
                        Text(strings.text('spy.voteResult', {
                          'player': _name(seat),
                          'votes': voteCounts[seat] ?? 0,
                        })),
                    ],
                  )
                : const SizedBox(height: 180),
          ),
        ),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed:
            _resultShown ? _finish : () => setState(() => _resultShown = true),
        child: Text(strings.text(_resultShown
            ? _isHost
                ? 'spy.finish'
                : 'common.back'
            : 'spy.revealRound')),
      ),
    ];
  }
}
