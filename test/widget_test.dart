import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/main.dart';

void main() {
  testWidgets('the app opens on the player tier picker', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('ስንት ሰዎች ይጫወታሉ?'), findsOneWidget);
    expect(find.text('ብቻ'), findsOneWidget);
    expect(find.text('ስድስት እና ከዚያ በላይ'), findsOneWidget);
  });

  testWidgets('own phones opens without starting a room', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('በሌሎች ስልኮች ይጫወቱ'));
    await tester.pumpAndSettle();

    expect(find.text('ክፍል ይክፈቱ'), findsOneWidget);
    expect(find.text('ክፍል ይቀላቀሉ'), findsOneWidget);
    expect(find.textContaining('የክፍል ኮድ:'), findsNothing);
  });
}
