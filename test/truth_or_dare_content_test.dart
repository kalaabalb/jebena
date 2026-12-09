import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/games/truth_or_dare/content_pack.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads both languages and keeps family and friends packs separate',
      () async {
    final amharic = await TruthOrDareContentPack.load('am');
    final english = await TruthOrDareContentPack.load('en');

    for (final pack in [amharic, english]) {
      expect(pack.family['truth'], isNotEmpty);
      expect(pack.family['dare'], isNotEmpty);
      expect(pack.friends['truth'], isNotEmpty);
      expect(pack.friends['dare'], isNotEmpty);
    }
    expect(english.family['truth']!.first, contains('Who'));
    expect(amharic.family['truth']!.first, contains('چا'));
  });
}
