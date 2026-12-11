import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import 'tap_duels_screen.dart';

final class TapDuelsGame implements JebenaGame {
  const TapDuelsGame();
  @override
  String get id => 'tap_duels';
  @override
  String get titleAm => 'የመታ ፍልሚያዎች';
  @override
  String get titleEn => 'Tap Duels';
  @override
  int get minPlayers => 2;
  @override
  int get maxPlayers => 4;
  @override
  DateTime get addedOn => DateTime(2026, 12, 11);

  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.touch_app),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('tap.summary')),
        ),
      );

  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      TapDuelsScreen(session: session);
}

const tapDuelsGame = TapDuelsGame();
