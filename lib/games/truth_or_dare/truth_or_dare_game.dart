import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import 'truth_or_dare_screen.dart';

final class TruthOrDareGame implements JebenaGame {
  const TruthOrDareGame();

  @override
  String get id => 'truth_or_dare';
  @override
  String get titleAm => 'ዕውነት ወይስ ድፍረት';
  @override
  String get titleEn => 'Truth or Dare';
  @override
  int get minPlayers => 2;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);

  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.casino_outlined),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('truthDare.summary')),
        ),
      );

  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      TruthOrDareScreen(session: session);
}

const truthOrDareGame = TruthOrDareGame();
