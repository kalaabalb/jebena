import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/content_selection.dart';
import '../../core/game_session.dart';
import '../../core/storage.dart';

class SpyScreen extends StatefulWidget {
  const SpyScreen({required this.session, super.key});
  final GameSession session;
  @override
  State<SpyScreen> createState() => _SpyScreenState();
}

class _SpyScreenState extends State<SpyScreen> {
  late final Future<_SpyRoundData> _round = _loadRound();
  int _phase = 0;
  int _privatePlayer = 0;
  int _voter = 0;
  int _vote = 0;
  bool _privateShown = false;
  bool _revealed = false;
  bool _reported = false;

  int get _players => widget.session.playerCount;
  String _name(int index, AppStrings strings) =>
      index < widget.session.playerNames.length
          ? widget.session.playerNames[index]
          : strings.text('players.name', {'index': index + 1});

  Future<_SpyRoundData> _loadRound() async {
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
    final previousWord = await const JebenaStorage().readString('spy.lastWord');
    final round = SpyRound.deal(
      categories: categories,
      playerCount: _players,
      random: Random(),
      previousWord: previousWord,
    );
    await const JebenaStorage().writeString('spy.lastWord', round.word);
    final categoryLabel = labels[round.category] ??
        AppStrings.forLocale(Locale(language))
            .text('spy.categoryName.${round.category}');
    return _SpyRoundData(round, categoryLabel);
  }

  void _finish() {
    if (_reported) return;
    _reported = true;
    final strings = AppStrings.of(context);
    for (var player = 0; player < _players; player++) {
      widget.session.reportScore(_name(player, strings), 0);
    }
    widget.session.completeRound();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final motion = MotionSettings.reducedMotion.value;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.spy'))),
      body: SafeArea(
        child: FutureBuilder<_SpyRoundData>(
          future: _round,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return Center(child: Text(strings.text('spy.loading')));
            }
            final data = snapshot.data!;
            final round = data.round;
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_phase == 0) ...[
                      Text(
                          strings.text('spy.passPhone',
                              {'player': _name(_privatePlayer, strings)}),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 28),
                      if (_privateShown)
                        Text(
                          _privatePlayer == round.spy
                              ? strings.text('spy.spyRole')
                              : '${strings.text('spy.word', {
                                      'word': round.word
                                    })}\n${strings.text('spy.category', {
                                      'category': data.categoryLabel
                                    })}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton(
                          onPressed: () => setState(() {
                            if (!_privateShown) {
                              _privateShown = true;
                            } else if (_privatePlayer + 1 < _players) {
                              _privatePlayer++;
                              _privateShown = false;
                            } else {
                              _phase = 1;
                            }
                          }),
                          child: Text(strings
                              .text(_privateShown ? 'spy.hide' : 'spy.reveal')),
                        ),
                      ),
                    ] else if (_phase == 1) ...[
                      Text(strings.text('spy.clueRound'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 52,
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => setState(() => _phase = 2),
                          child: Text(strings.text('spy.vote')),
                        ),
                      ),
                    ] else if (_phase == 2) ...[
                      Text(
                          strings.text(
                              'spy.voter', {'player': _name(_voter, strings)}),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      DropdownButton<int>(
                        value: _vote,
                        isExpanded: true,
                        items: [
                          for (var player = 0; player < _players; player++)
                            DropdownMenuItem(
                                value: player,
                                child: Text(_name(player, strings))),
                        ],
                        onChanged: (value) =>
                            setState(() => _vote = value ?? 0),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 52,
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => setState(() {
                            if (_voter + 1 == _players) {
                              _phase = 3;
                            } else {
                              _voter++;
                              _vote = 0;
                            }
                          }),
                          child: Text(strings.text(_voter + 1 == _players
                              ? 'spy.revealRound'
                              : 'spy.vote')),
                        ),
                      ),
                    ] else ...[
                      AnimatedRotation(
                        turns: _revealed ? 0 : .5,
                        duration: motion
                            ? Duration.zero
                            : const Duration(milliseconds: 450),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: _revealed
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                        Text(
                                            strings.text('spy.spyWas', {
                                              'player':
                                                  _name(round.spy, strings)
                                            }),
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineSmall),
                                        const SizedBox(height: 12),
                                        Text(
                                            strings.text('spy.wordWas',
                                                {'word': round.word}),
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge),
                                      ])
                                : const SizedBox(width: 220, height: 110),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 52,
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _revealed
                              ? _finish
                              : () => setState(() => _revealed = true),
                          child: Text(strings.text(
                              _revealed ? 'spy.finish' : 'spy.revealRound')),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SpyRoundData {
  const _SpyRoundData(this.round, this.categoryLabel);

  final SpyRound round;
  final String categoryLabel;
}
