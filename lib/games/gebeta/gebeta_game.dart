import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import 'gebeta_screen.dart';

final class GebetaGame implements JebenaGame {
  const GebetaGame();

  @override
  String get id => 'gebeta';
  @override
  String get titleAm => 'ገበጣ';
  @override
  String get titleEn => 'Gebeta';
  @override
  int get minPlayers => 1;
  @override
  int get maxPlayers => 2;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);

  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.circle_outlined),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('gebeta.summary')),
        ),
      );

  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      GebetaScreen(session: session);
}

const gebetaGame = GebetaGame();
