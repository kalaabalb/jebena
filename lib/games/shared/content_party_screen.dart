import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/localization.dart';
import '../../core/content_selection.dart';
import '../../core/game_session.dart';

class ContentPartyScreen extends StatefulWidget {
  const ContentPartyScreen({
    required this.session,
    required this.assetPrefix,
    required this.localizationKey,
    required this.isProverb,
    super.key,
  });

  final GameSession session;
  final String assetPrefix;
  final String localizationKey;
  final bool isProverb;

  @override
  State<ContentPartyScreen> createState() => _ContentPartyScreenState();
}

class _ContentPartyScreenState extends State<ContentPartyScreen> {
  late final Future<_PartyPack> _pack = _loadPack();
  final _random = Random();
  Map<String, String>? _item;
  bool _revealed = false;
  bool _reported = false;

  Future<_PartyPack> _loadPack() async {
    final language =
        Localizations.localeOf(context).languageCode == 'en' ? 'en' : 'am';
    final source =
        await rootBundle.loadString('${widget.assetPrefix}/$language.json');
    final json = jsonDecode(source) as Map<String, dynamic>;
    return _PartyPack(
      sample: json['sample'] == true,
      items: (json['items'] as List)
          .cast<Map<String, dynamic>>()
          .map((item) => item.map((key, value) => MapEntry(key, '$value')))
          .toList(),
    );
  }

  void _next(List<Map<String, String>> items) {
    setState(() {
      _item = selectWithoutRepeat(items, _item, _random);
      _revealed = false;
    });
  }

  void _finish() {
    if (_reported) return;
    _reported = true;
    final names = widget.session.playerNames;
    for (var index = 0; index < widget.session.playerCount; index++) {
      widget.session.reportScore(
        index < names.length
            ? names[index]
            : AppStrings.of(context).text('players.name', {'index': index + 1}),
        0,
      );
    }
    widget.session.completeRound();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.text(widget.localizationKey))),
      body: SafeArea(
        child: FutureBuilder<_PartyPack>(
          future: _pack,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final pack = snapshot.data!;
            _item ??= pack.items.first;
            final item = _item!;
            final prompt = widget.isProverb ? item['first']! : item['prompt']!;
            final answer = widget.isProverb ? item['ending']! : item['answer']!;
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  if (pack.sample)
                    Text(strings.text('content.sample'),
                        textAlign: TextAlign.center),
                  const Spacer(),
                  Text(
                    strings.text(widget.isProverb
                        ? 'content.firstHalf'
                        : 'content.riddle'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    prompt,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  if (_revealed) ...[
                    const SizedBox(height: 24),
                    Text(strings.text('content.answer', {'answer': answer}),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge),
                  ],
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _revealed
                          ? () => _next(pack.items)
                          : () => setState(() => _revealed = true),
                      child: Text(strings
                          .text(_revealed ? 'content.next' : 'content.reveal')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: _finish,
                      child: Text(strings.text('content.finish')),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PartyPack {
  const _PartyPack({required this.sample, required this.items});
  final bool sample;
  final List<Map<String, String>> items;
}
