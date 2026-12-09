import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import 'act_it_out_screen.dart';

final class ActItOutGame implements JebenaGame {
  const ActItOutGame();
  @override
  String get id => 'act_it_out';
  @override
  String get titleAm => 'በትወና ያሳዩ';
  @override
  String get titleEn => 'Act It Out';
  @override
  int get minPlayers => 3;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);
  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.screen_rotation_alt_outlined),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('act.summary')),
        ),
      );
  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      ActItOutScreen(session: session);
}

const actItOutGame = ActItOutGame();
