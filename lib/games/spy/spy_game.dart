import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import 'spy_screen.dart';

final class SpyGame implements JebenaGame {
  const SpyGame();
  @override
  String get id => 'spy';
  @override
  String get titleAm => 'ሰላይ';
  @override
  String get titleEn => 'Spy';
  @override
  int get minPlayers => 3;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);
  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.visibility_off_outlined),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('spy.summary')),
        ),
      );
  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      SpyScreen(session: session);
}

const spyGame = SpyGame();
