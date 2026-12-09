import 'package:flutter/widgets.dart';

import '../core/storage.dart';

class AppLanguage {
  AppLanguage._();

  static final ValueNotifier<Locale> locale =
      ValueNotifier<Locale>(const Locale('am'));

  static Future<void> load() async {
    if (await const JebenaStorage().readString('language') == 'en') {
      locale.value = const Locale('en');
    }
  }

  static Future<void> toggle() async {
    await setLocale(Locale(locale.value.languageCode == 'am' ? 'en' : 'am'));
  }

  static Future<void> setLocale(Locale value) async {
    locale.value = value;
    await const JebenaStorage().writeString('language', value.languageCode);
  }
}

/// Small offline translation table. Amharic is the fallback language.
class AppStrings {
  AppStrings._(this.isEnglish);

  final bool isEnglish;

  static AppStrings of(BuildContext context) => AppStrings._(
        Localizations.localeOf(context).languageCode == 'en',
      );

  static AppStrings forLocale(Locale locale) =>
      AppStrings._(locale.languageCode == 'en');

  String text(String key, [Map<String, Object> values = const {}]) {
    final value = (isEnglish ? _english : _amharic)[key] ?? key;
    return values.entries.fold(
        value,
        (text, entry) =>
            text.replaceAll('{${entry.key}}', entry.value.toString()));
  }
}

const _english = <String, String>{
  'app.title': 'Jebena',
  'home.prompt': 'How many are playing?',
  'home.empty': 'Games for this group are coming soon.',
  'game.new': 'New',
  'tier.solo': 'Solo',
  'tier.pair': 'Pair',
  'tier.trio': 'Trio',
  'tier.quartet': 'Quartet',
  'tier.party': 'Party',
  'game.summary': 'Two teams take turns finding answers to word clues.',
  'game.chooseSet': 'Choose a question set',
  'quiz.prepare': 'Prepare {set}',
  'quiz.edit': 'Edit {team}',
  'quiz.teamName': 'Team name',
  'common.cancel': 'Cancel',
  'common.save': 'Save',
  'quiz.finished': 'Finished!',
  'quiz.playAgain': 'Play again',
  'quiz.ready': '{team}, ready?',
  'common.start': 'Start',
  'common.back': 'Back',
  'question.fillAll': 'Please fill in every field.',
  'question.title': 'Question {index}/6',
  'question.wordLabel': 'Clue word',
  'question.promptLabel': 'Question',
  'question.answers': 'Answers',
  'question.answerLabel': 'Answer {index}',
  'question.saveNext': 'Save and next question',
  'question.finish': 'Finish',
  'question.answered': 'Answered: {count}/7',
  'question.mark': 'Mark answered',
  'question.skip': 'Next answer',
  'question.results': 'Results',
  'question.score': '{team} score: {score}',
  'question.continue': 'Continue',
  'question.gameOver': 'Time is up',
  'question.resultsTitle': 'Results:',
  'question.return': 'Return to board',
  'set.create': 'Create new',
  'set.createTitle': 'Create a question set',
  'set.instructions':
      'Create six questions to play, each with one clue word and seven possible answers.',
  'set.start': 'Start',
  'set.tip': 'Tip: prepare your words and clues before you begin.',
  'set.listTitle': 'Question sets',
  'settings.title': 'Settings',
  'settings.language': 'Language',
  'settings.reducedMotion': 'Reduce motion',
  'players.title': 'Player names and avatars',
  'players.name': 'Player {index}',
  'players.save': 'Continue',
  'players.teamsNeedPlayers': 'Put at least one player on each team.',
  'scoreboard.title': 'Scoreboard',
  'scoreboard.empty': 'No completed games yet.',
  'scoreboard.score': '{name}: {score}',
  'team.one': 'Team 1',
  'team.two': 'Team 2',
  'winner.team': '{team} wins! ({score} - {otherScore})',
  'winner.draw': 'Draw! ({score} - {otherScore})',
  'scoreboard.total': 'Evening total: {score}',
  'scoreboard.newEvening': 'New evening',
  'scoreboard.resetConfirm':
      'Start a new evening and clear all current scores?',
  'scoreboard.reset': 'Start new evening',
  'game.unknown': 'Game',
  'quiz.turn': "{team}'s turn",
  'quiz.scoreLabel': 'Score: {score}',
  'question.answeredButton': 'Answered ({count}/7)',
  'session.round': 'Round {round} of 3',
  'session.startRound': 'Play round {round}',
  'session.nextRound': 'Continue to next round',
  'session.finish': 'Finish evening',
  'session.roundComplete': 'Round complete',
  'session.eveningComplete': 'Evening complete',
  'session.chooseGame': 'Choose a game for this round',
  'calendar.gregorian': 'Use Gregorian dates',
  'calendar.ethiopian': 'Use Ethiopian dates',
  'language.english': 'English',
  'language.amharic': 'አማርኛ',
  'round.1': 'Abol',
  'round.2': 'Tona',
  'round.3': 'Baraka',
  'gebeta.computer': 'Computer',
  'gebeta.turn': "{player}'s turn",
  'gebeta.captured': 'Captured: {score}',
  'gebeta.finished': 'Game complete',
  'gebeta.winner': '{player} wins',
  'gebeta.draw': 'Draw',
  'gebeta.summary':
      'Sow seeds around the board and capture from opposite pits.',
  'gebeta.player': 'Player {index}',
  'game.gebeta': 'Gebeta',
  'gebeta.hint': 'Choose a pit on your row. Pass the phone after each move.',
  'gebeta.pit': 'Player {player}, pit {pit}: {seeds} seeds',
  'game.truthDare': 'Truth or Dare',
  'truthDare.summary': 'Spin to choose a prompt for the next player.',
  'truthDare.player': "{player}'s turn",
  'truthDare.familyPack': 'Family pack',
  'truthDare.friendsPack': 'Friends pack (optional)',
  'truthDare.spin': 'Spin',
  'truthDare.truth': 'Truth',
  'truthDare.dare': 'Dare',
  'truthDare.nextPlayer': 'Next player',
  'truthDare.finish': 'Finish round',
  'truthDare.friendsEnabled': 'Friends pack enabled',
};

const _amharic = <String, String>{
  'app.title': 'ጀበና',
  'home.prompt': 'ስንት ሰዎች ይጫወታሉ?',
  'home.empty': 'ለዚህ ቡድን የሚሆኑ ጨዋታዎች በቅርቡ ይጨመራሉ።',
  'game.new': 'አዲስ',
  'tier.solo': 'ብቻ',
  'tier.pair': 'ጥንድ',
  'tier.trio': 'ሶስት',
  'tier.quartet': 'አራት',
  'tier.party': 'ስድስት እና ከዚያ በላይ',
  'game.summary': 'ሁለት ቡድኖች ተራ በተራ ለቃል ፍንጮች መልስ ያገኛሉ።',
  'game.chooseSet': 'የጥያቄ ስብስብ ይምረጡ',
  'quiz.prepare': '{set} ያዘጋጁ',
  'quiz.edit': '{team} ያስተካክሉ',
  'quiz.teamName': 'የቡድን ስም',
  'common.cancel': 'ሰርዝ',
  'common.save': 'አስቀምጥ',
  'quiz.finished': 'አበቃ!',
  'quiz.playAgain': 'እንደገና ይጫወቱ',
  'quiz.ready': '{team}, ዝግጁ?',
  'common.start': 'ጀምር',
  'common.back': 'ተመለስ',
  'question.fillAll': 'እባክዎ ሁሉንም ቦታዎች ይሙሉ።',
  'question.title': 'ጥያቄ {index}/6',
  'question.wordLabel': 'የፍንጭ ቃል',
  'question.promptLabel': 'ጥያቄ',
  'question.answers': 'መልሶች',
  'question.answerLabel': 'መልስ {index}',
  'question.saveNext': 'አስቀምጥና ወደ ቀጣዩ ጥያቄ',
  'question.finish': 'ጨርስ',
  'question.answered': 'የተመለሱ: {count}/7',
  'question.mark': 'መልስ ምልክት አድርግ',
  'question.skip': 'ቀጣይ መልስ',
  'question.results': 'ውጤት',
  'question.score': '{team} ነጥብ: {score}',
  'question.continue': 'ቀጥል',
  'question.gameOver': 'ጊዜው አልቋል',
  'question.resultsTitle': 'ውጤቶች:',
  'question.return': 'ወደ ሰሌዳው ተመለስ',
  'set.create': 'አዲስ ይፍጠሩ',
  'set.createTitle': 'አዲስ የጥያቄ ስብስብ ይፍጠሩ',
  'set.instructions':
      'ለመጫወት 6 ጥያቄዎች ይፍጠሩ፤ እያንዳንዱ አንድ የፍንጭ ቃልና 7 ሊሆኑ የሚችሉ መልሶች ይኖሩታል።',
  'set.start': 'ጀምር',
  'set.tip': 'ጠቃሚ: ከመጀመርዎ በፊት ቃላትዎንና ፍንጮችዎን ያዘጋጁ።',
  'set.listTitle': 'የጥያቄ ስብስቦች',
  'settings.title': 'ቅንብሮች',
  'settings.language': 'ቋንቋ',
  'settings.reducedMotion': 'እንቅስቃሴን ቀንስ',
  'players.title': 'የተጫዋቾች ስሞችና አምሳያዎች',
  'players.name': 'ተጫዋች {index}',
  'players.save': 'ቀጥል',
  'players.teamsNeedPlayers': 'በእያንዳንዱ ቡድን ቢያንስ አንድ ተጫዋች ይመድቡ።',
  'scoreboard.title': 'የውጤት ሰሌዳ',
  'scoreboard.empty': 'ገና የተጠናቀቀ ጨዋታ የለም።',
  'scoreboard.score': '{name}: {score}',
  'team.one': 'ቡድን 1',
  'team.two': 'ቡድን 2',
  'winner.team': '{team} አሸንፈዋል! ({score} - {otherScore})',
  'winner.draw': 'አቻ! ({score} - {otherScore})',
  'scoreboard.total': 'የምሽቱ ድምር: {score}',
  'scoreboard.newEvening': 'አዲስ ምሽት',
  'scoreboard.resetConfirm': 'አዲስ ምሽት ጀምረው የአሁኑን ውጤት ማጽዳት ይፈልጋሉ?',
  'scoreboard.reset': 'አዲስ ምሽት ጀምር',
  'game.unknown': 'ጨዋታ',
  'quiz.turn': 'የ{team} ተራ',
  'quiz.scoreLabel': 'ነጥብ: {score}',
  'question.answeredButton': 'የተመለሱት ({count}/7)',
  'session.round': 'ዙር {round} ከ3',
  'session.startRound': 'ዙር {round} ይጫወቱ',
  'session.nextRound': 'ወደ ቀጣዩ ዙር ይቀጥሉ',
  'session.finish': 'ምሽቱን ጨርስ',
  'session.roundComplete': 'ዙሩ ተጠናቋል',
  'session.eveningComplete': 'ምሽቱ ተጠናቋል',
  'session.chooseGame': 'ለዚህ ዙር ጨዋታ ይምረጡ',
  'calendar.gregorian': 'የጎርጎርዮሳዊ ቀን ይጠቀሙ',
  'calendar.ethiopian': 'የኢትዮጵያ ቀን ይጠቀሙ',
  'language.english': 'English',
  'language.amharic': 'አማርኛ',
  'round.1': 'አቦል',
  'round.2': 'ቶና',
  'round.3': 'በረካ',
  'gebeta.computer': 'ኮምፒውተር',
  'gebeta.turn': 'የ{player} ተራ',
  'gebeta.captured': 'የተያዙ: {score}',
  'gebeta.finished': 'ጨዋታው ተጠናቋል',
  'gebeta.winner': '{player} አሸነፈ',
  'gebeta.draw': 'አቻ',
  'gebeta.summary': 'ዘሮችን በሰሌዳው ያሰራጩና ከተቃራኒ ጉድጓድ ይያዙ።',
  'gebeta.player': 'ተጫዋች {index}',
  'game.gebeta': 'ገበጣ',
  'gebeta.hint': 'በራስዎ ረድፍ ያለ ጉድጓድ ይምረጡ። ከዙር በኋላ ስልኩን ያስተላልፉ።',
  'gebeta.pit': 'የተጫዋች {player} ጉድጓድ {pit}: {seeds} ዘሮች',
  'game.truthDare': 'ዕውነት ወይስ ድፍረት',
  'truthDare.summary': 'ለቀጣዩ ተጫዋች ጥያቄ ለመምረጥ ያሽከርክሩ።',
  'truthDare.player': 'የ{player} ተራ',
  'truthDare.familyPack': 'የቤተሰብ ጥያቄዎች',
  'truthDare.friendsPack': 'የጓደኞች ጥያቄዎች (አማራጭ)',
  'truthDare.spin': 'አሽከርክር',
  'truthDare.truth': 'እውነት',
  'truthDare.dare': 'ድፍረት',
  'truthDare.nextPlayer': 'ቀጣይ ተጫዋች',
  'truthDare.finish': 'ዙሩን ጨርስ',
  'truthDare.friendsEnabled': 'የጓደኞችን ጥያቄዎች አንቃ',
};
