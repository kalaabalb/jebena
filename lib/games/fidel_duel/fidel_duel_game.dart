import 'package:flutter/material.dart';

import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import '../../app/localization.dart';
import 'screens/home_screen.dart';

final class FidelDuelGame implements JebenaGame {
  const FidelDuelGame();

  @override
  String get id => 'fidel_duel';
  @override
  String get titleAm => 'ፊደል ቃል ዱኤል';
  @override
  String get titleEn => 'Fidel Word Duel';
  @override
  int get minPlayers => 2;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 11, 14);

  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.extension),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('game.summary')),
        ),
      );

  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      FidelDuelLibraryScreen(session: session);
}

const fidelDuelGame = FidelDuelGame();
