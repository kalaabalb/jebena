import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/app/session_flow_screen.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/core/jebena_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CallbackGame implements JebenaGame {
  int previewBuilds = 0;
  int gameBuilds = 0;

  @override
  String get id => 'callback_game';
  @override
  String get titleAm => 'ጨዋታ';
  @override
  String get titleEn => 'Callback Game';
  @override
  int get minPlayers => 1;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026);

  @override
  Widget buildPreview(BuildContext context, GameSession session) {
    previewBuilds++;
    throw StateError('The session flow must not launch the preview.');
  }

  @override
  Widget buildGame(BuildContext context, GameSession session) {
    gameBuilds++;
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () {
            session.reportScore('ሀና', 7);
            session.completeRound();
          },
          child: const Text('Complete game'),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shell launches buildGame and completes through session callback',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final game = _CallbackGame();
    await tester.pumpWidget(MaterialApp(
      home: GameSessionFlowScreen(
        game: game,
        session: GameSession(
          playerCount: 1,
          playerNames: const ['ሀና'],
          gameId: game.id,
        ),
      ),
    ));

    await tester.tap(find.text('Play round 1'));
    await tester.pumpAndSettle();
    expect(game.gameBuilds, 1);
    expect(game.previewBuilds, 0);

    await tester.tap(find.text('Complete game'));
    await tester.pumpAndSettle();
    expect(find.text('Abol'), findsOneWidget);
    expect(find.text('ሀና: 7'), findsOneWidget);
    expect(game.previewBuilds, 0);
  });
}
