import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/app/app_theme.dart';
import 'package:jebena/core/game_session.dart';
import 'package:jebena/games/truth_or_dare/truth_or_dare_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('friends pack starts disabled and round reports zero scores',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scores = <String, int>{};
    var completed = false;
    final session = GameSession(
      playerCount: 2,
      playerNames: const ['ሀና', 'ሚኪ'],
      onScore: (player, points) => scores[player] = points,
      onComplete: () => completed = true,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('am'),
      supportedLocales: const [Locale('am'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: JebenaTheme.dark,
      home: TruthOrDareScreen(session: session),
    ));
    await tester.pumpAndSettle();

    final packSwitch =
        tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(packSwitch.value, isFalse);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance())
          .getString('truth_dare_friends_enabled'),
      'true',
    );

    await tester.tap(find.text('አሽከርክር'));
    await tester.pumpAndSettle();
    expect(find.byType(Card), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(TextButton),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byType(TextButton));
    expect(completed, isTrue);
    expect(scores, {'ሀና': 0, 'ሚኪ': 0});
  });
}
