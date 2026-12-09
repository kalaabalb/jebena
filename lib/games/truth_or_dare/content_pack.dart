import 'dart:convert';

import 'package:flutter/services.dart';

class TruthOrDareContentPack {
  const TruthOrDareContentPack({required this.family, required this.friends});

  final Map<String, List<String>> family;
  final Map<String, List<String>> friends;

  static Future<TruthOrDareContentPack> load(String languageCode) async {
    final language = languageCode == 'en' ? 'en' : 'am';
    final source = await rootBundle.loadString(
      'assets/content/truth_or_dare/$language.json',
    );
    final json = jsonDecode(source) as Map<String, dynamic>;
    return TruthOrDareContentPack(
      family: _readPack(json['family'] as Map<String, dynamic>),
      friends: _readPack(json['friends'] as Map<String, dynamic>),
    );
  }

  static Map<String, List<String>> _readPack(Map<String, dynamic> json) => {
        'truth': List<String>.from(json['truth'] as List),
        'dare': List<String>.from(json['dare'] as List),
      };
}
