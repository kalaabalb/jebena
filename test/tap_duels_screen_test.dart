import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/games/tap_duels/tap_duels_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('five missed Quick Reaction rounds finish exactly once',
      (tester) async {
    await _openTapDuels(tester, Random(16));
    await tester.tap(find.text('Quick Reaction'));
    await tester.pump();

    // Each round is a random signal delay below three seconds plus a
    // three-second response window. Thirty-one fake seconds covers five.
    await tester.pump(const Duration(seconds: 31));

    expect(find.text('Round 5/5'), findsOneWidget);
    expect(find.text('Draw!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Round 5/5'), findsOneWidget);
    expect(find.text('Draw!'), findsOneWidget);
  });

  testWidgets('winning round one leaves no stale timer after five seconds',
      (tester) async {
    await _openTapDuels(tester, Random(16));
    await tester.tap(find.text('Quick Reaction'));
    await tester.pump();

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('GO!'), findsOneWidget);
    await tester.tap(find.text('A'));
    await tester.pump();
    expect(find.text('Round 2/5'), findsOneWidget);

    // The next seeded signal appears before the old (uncancelled) three-second
    // callback would have reset it. It remains visible throughout the wait.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('GO!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('GO!'), findsOneWidget);
    expect(find.text('Round 2/5'), findsOneWidget);
  });

  testWidgets('leaving Quick Reaction mid-round cancels its timers',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => TapDuelsScreen(
                session: GameSession(playerCount: 2),
                random: Random(16),
              ),
            )),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick Reaction'));
    await tester.pump(const Duration(milliseconds: 100));

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openTapDuels(WidgetTester tester, Random random) async {
  await tester.pumpWidget(MaterialApp(
    home: TapDuelsScreen(
      session: GameSession(playerCount: 2, playerNames: const ['A', 'B']),
      random: random,
    ),
  ));
  await tester.pumpAndSettle();
}
