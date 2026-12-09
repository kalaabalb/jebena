import 'package:flutter/services.dart';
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
    expect(amharic.family['truth']!.first, contains('ማን'));
  });

  test('Amharic prompts use Ethiopic, not Arabic, with matching list sizes',
      () async {
    final amharicText = await rootBundle
        .loadString('assets/content/truth_or_dare/am.json');
    final amharic = await TruthOrDareContentPack.load('am');
    final english = await TruthOrDareContentPack.load('en');
    expect(RegExp(r'[\u1200-\u137F]').hasMatch(amharicText), isTrue);
    expect(
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]')
          .hasMatch(amharicText),
      isFalse,
    );
    for (final pack in ['family', 'friends']) {
      final amharicPack = pack == 'family' ? amharic.family : amharic.friends;
      final englishPack = pack == 'family' ? english.family : english.friends;
      for (final kind in ['truth', 'dare']) {
        expect(amharicPack[kind], hasLength(englishPack[kind]!.length));
      }
    }
  });
}
