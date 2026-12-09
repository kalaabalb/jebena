import 'package:flutter/material.dart';

import '../../app/localization.dart';
import '../../core/game_session.dart';
import '../../core/jebena_game.dart';
import '../shared/content_party_screen.dart';

final class ProverbsGame implements JebenaGame {
  const ProverbsGame();
  @override
  String get id => 'proverbs';
  @override
  String get titleAm => 'ተረትና ምሳሌ';
  @override
  String get titleEn => 'Proverbs';
  @override
  int get minPlayers => 2;
  @override
  int get maxPlayers => 12;
  @override
  DateTime get addedOn => DateTime(2026, 12, 10);
  @override
  Widget buildPreview(BuildContext context, GameSession session) => Card(
        child: ListTile(
          leading: const Icon(Icons.menu_book_outlined),
          title: Text(AppStrings.of(context).isEnglish ? titleEn : titleAm),
          subtitle: Text(AppStrings.of(context).text('proverbs.summary')),
        ),
      );
  @override
  Widget buildGame(BuildContext context, GameSession session) =>
      ContentPartyScreen(
        session: session,
        assetPrefix: 'assets/content/proverbs',
        localizationKey: 'game.proverbs',
        isProverb: true,
      );
}

const proverbsGame = ProverbsGame();
