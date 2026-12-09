import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import '../shared/content_party_screen.dart';

final class RiddlesGame implements JebenaGame {
  const RiddlesGame();
  @override
  String get id => 'riddles';
  @override
  String get titleAm => 'ዕንቆቅልሽ';
  @override
  String get titleEn => 'Riddles';
  @override
  int get minPlayers => 2;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);
  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.question_mark),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('riddles.summary')),
        ),
      );
  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      ContentPartyScreen(
        session: session,
        assetPrefix: 'assets/content/riddles',
        localizationKey: 'game.riddles',
        isProverb: false,
      );
}

const riddlesGame = RiddlesGame();
