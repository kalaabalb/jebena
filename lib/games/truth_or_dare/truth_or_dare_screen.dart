import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../../app/localization.dart';
import '../../app/motion_settings.dart';
import '../../core/game_session.dart';
import '../../core/storage.dart';
import 'content_pack.dart';

class TruthOrDareScreen extends StatefulWidget {
  const TruthOrDareScreen({required this.session, super.key});

  final GameSession session;

  @override
  State<TruthOrDareScreen> createState() => _TruthOrDareScreenState();
}

class _TruthOrDareScreenState extends State<TruthOrDareScreen> {
  late Future<TruthOrDareContentPack> _pack;
  final Random _random = Random();
  int _playerIndex = 0;
  double _spinTurns = 0;
  String? _prompt;
  String? _promptType;
  bool _friendsEnabled = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _pack = TruthOrDareContentPack.load(AppLanguage.locale.value.languageCode);
    _loadFriendsPreference();
  }

  Future<void> _loadFriendsPreference() async {
    final enabled =
        await const JebenaStorage().readString('truth_dare_friends_enabled') ==
            'true';
    if (mounted) setState(() => _friendsEnabled = enabled);
  }

  String _playerAt(int index, AppStrings strings) {
    if (index < widget.session.playerNames.length) {
      return widget.session.playerNames[index];
    }
    return strings.text('players.name', {'index': index + 1});
  }

  Future<void> _setFriendsEnabled(bool enabled) async {
    setState(() => _friendsEnabled = enabled);
    await const JebenaStorage().writeString(
      'truth_dare_friends_enabled',
      enabled.toString(),
    );
  }

  Future<void> _spin() async {
    final pack = await _pack;
    if (!mounted) return;
    final isTruth = _random.nextBool();
    final kind = isTruth ? 'truth' : 'dare';
    final prompts = [
      ...pack.family[kind]!,
      if (_friendsEnabled) ...pack.friends[kind]!,
    ];
    setState(() {
      final target = isTruth ? 0.75 : 0.25;
      final remainder = _spinTurns % 1;
      final alignment = (target - remainder + 1) % 1;
      _spinTurns += 3 + _random.nextInt(3) + alignment;
      _promptType = kind;
      _prompt = prompts[_random.nextInt(prompts.length)];
    });
  }

  void _nextPlayer() {
    setState(() {
      _playerIndex = (_playerIndex + 1) % widget.session.playerCount;
      _prompt = null;
      _promptType = null;
    });
  }

  void _finishRound() {
    if (_finishing) return;
    _finishing = true;
    final strings = AppStrings.of(context);
    for (var index = 0; index < widget.session.playerCount; index++) {
      widget.session.reportScore(_playerAt(index, strings), 0);
    }
    widget.session.completeRound();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final reducedMotion = MotionSettings.reducedMotion.value;
    return Scaffold(
      appBar: AppBar(title: Text(strings.text('game.truthDare'))),
      body: SafeArea(
        child: FutureBuilder<TruthOrDareContentPack>(
          future: _pack,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  strings.text('truthDare.player', {
                    'player': _playerAt(_playerIndex, strings),
                  }),
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                SwitchListTile(
                  title: Text(strings.text('truthDare.friendsPack')),
                  subtitle: Text(strings.text('truthDare.friendsEnabled')),
                  value: _friendsEnabled,
                  onChanged: _setFriendsEnabled,
                ),
                const SizedBox(height: 24),
                Center(
                  child: SizedBox(
                    width: 200,
                    height: 200,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedRotation(
                          turns: _spinTurns,
                          duration: reducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 1100),
                          curve: Curves.easeOutCubic,
                          child: _PromptWheel(size: 184, strings: strings),
                        ),
                        const Positioned(
                          top: 0,
                          child: Icon(
                            Icons.arrow_drop_down,
                            size: 42,
                            color: JebenaTheme.cream,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _spin,
                  icon: const Icon(Icons.casino),
                  label: Text(strings.text('truthDare.spin')),
                ),
                if (_prompt != null) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            strings.text(
                              _promptType == 'truth'
                                  ? 'truthDare.truth'
                                  : 'truthDare.dare',
                            ),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _prompt!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _nextPlayer,
                    child: Text(strings.text('truthDare.nextPlayer')),
                  ),
                ],
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _finishRound,
                  child: Text(strings.text('truthDare.finish')),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PromptWheel extends StatelessWidget {
  const _PromptWheel({required this.size, required this.strings});

  final double size;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _PromptWheelPainter()),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: size / 2 - 12,
                child: Text(
                  strings.text('truthDare.truth'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: JebenaTheme.cream,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: size / 2 - 12,
                child: Text(
                  strings.text('truthDare.dare'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: JebenaTheme.background,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ),
          ],
        ),
      );
}

class _PromptWheelPainter extends CustomPainter {
  const _PromptWheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius - 3);
    final first = Paint()..color = JebenaTheme.terracotta;
    final second = Paint()..color = JebenaTheme.saffron;
    canvas.drawArc(bounds, -pi / 2, pi, true, first);
    canvas.drawArc(bounds, pi / 2, pi, true, second);
    canvas.drawCircle(
      center,
      radius * 0.13,
      Paint()..color = JebenaTheme.cream,
    );
    final outline = Paint()
      ..color = JebenaTheme.cream
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(center, radius - 3, outline);
  }

  @override
  bool shouldRepaint(covariant _PromptWheelPainter oldDelegate) => false;
}
