// YouTube upload text for an episode: titles, a description and tags, in
// English and Tamil, written by Gemini (the free key in Settings) from the script.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/app_settings.dart';

class UploadText {
  final List<String> titles;
  final String description;
  final List<String> tags;
  final List<String> titlesTa;
  final String descriptionTa;
  final String shortTitle;
  final String thumbWords, thumbWordsTa; // up to 3 big words for the thumbnail
  UploadText(this.titles, this.description, this.tags, this.titlesTa, this.descriptionTa, this.shortTitle,
      {this.thumbWords = '', this.thumbWordsTa = ''});

  /// Everything as one text file, ready to copy into YouTube.
  String get asText => [
        'TITLES', ...titles, '', 'DESCRIPTION', description, '', 'TAGS', tags.join(', '), '', //
        'தலைப்புகள்', ...titlesTa, '', 'விளக்கம்', descriptionTa, '', 'SHORT TITLE', shortTitle,
      ].join('\n');

  factory UploadText.fromJson(Map j) {
    List<String> list(Object? v) => [for (final x in (v as List? ?? const [])) '$x'.trim()].where((x) => x.isNotEmpty).toList();
    final t = UploadText(list(j['titles']), '${j['description'] ?? ''}'.trim(), list(j['tags']), list(j['titles_ta']),
        '${j['description_ta'] ?? ''}'.trim(), '${j['short_title'] ?? ''}'.trim(),
        thumbWords: '${j['thumbnail'] ?? ''}'.trim(), thumbWordsTa: '${j['thumbnail_ta'] ?? ''}'.trim());
    if (t.titles.isEmpty || t.description.isEmpty) throw const FormatException('titles or description missing');
    return t;
  }
}

String uploadPrompt(String title, String script) => '''You write YouTube upload text for "Golden Seed Stories", an animated family mystery series
(an Indian village, a magic golden tree, comedy, sci-fi). Viewers are worldwide; the Tamil channel is "தங்க விதை கதைகள்".
Episode title: "$title". Script:
$script

Write:
- "titles": 3 English titles, each under 70 characters, curiosity-driven, no clickbait lies, include "Golden Seed".
- "description": English, 3 short paragraphs: a hook question, what happens (no spoilers of the twist), an invitation to subscribe; then 5 hashtags.
- "tags": 15 English search tags.
- "titles_ta": 3 Tamil titles (spoken Tamil, Tamil script).
- "description_ta": the description in natural spoken Tamil.
- "short_title": a title for the Short, under 50 characters, ending with a question.
- "thumbnail": 1 to 3 short, strange English words for the thumbnail; "thumbnail_ta": the same idea in Tamil script, 1 to 3 words.
Answer with ONLY JSON: {"titles": [...], "description": "...", "tags": [...], "titles_ta": [...], "description_ta": "...", "short_title": "...", "thumbnail": "...", "thumbnail_ta": "..."}''';

Future<UploadText> writeUploadText(String title, String script,
    {http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw const FormatException('Add your Gemini key in Settings first (it is free).');
  final m = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client();
  var why = '';
  for (var attempt = 0; attempt < 3; attempt++) {
    http.Response r;
    try {
      r = await h
          // slow or busy: the next try uses the quick light model
          .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/${attempt == 0 ? m : 'gemini-flash-lite-latest'}:generateContent'),
              headers: {'Content-Type': 'application/json', 'x-goog-api-key': k},
              body: jsonEncode({
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': uploadPrompt(title, script)}
                    ]
                  }
                ],
                'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.8},
              }))
          .timeout(Duration(minutes: attempt == 0 ? 3 : 2));
    } on TimeoutException {
      why = 'Gemini took too long';
      continue;
    }
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode == 503 || r.statusCode == 500) {
      why = 'Gemini is busy';
      await wait(Duration(seconds: 15 * (attempt + 1)));
      continue;
    }
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        msg = '$msg: ${((jsonDecode(body) as Map)['error'] as Map)['message']}';
      } catch (_) {}
      throw FormatException('Gemini could not write it ($msg).');
    }
    final parts = ((((jsonDecode(body) as Map)['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
    var text = (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join();
    final i = text.indexOf('{'), j = text.lastIndexOf('}');
    if (i < 0 || j <= i) {
      why = 'no JSON in the answer';
      continue;
    }
    text = text.substring(i, j + 1);
    try {
      return UploadText.fromJson(jsonDecode(text) as Map);
    } on FormatException catch (e) {
      why = e.message;
    }
  }
  throw FormatException('Gemini could not write the upload text ($why). Try again later.');
}

/// Shows the upload text with a copy button on every piece.
class UploadTextPage extends StatefulWidget {
  final String title, script;
  const UploadTextPage({super.key, required this.title, required this.script});
  @override
  State<UploadTextPage> createState() => _UploadTextPageState();
}

class _UploadTextPageState extends State<UploadTextPage> {
  UploadText? _t;
  String? _error;

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    setState(() {
      _t = null;
      _error = null;
    });
    try {
      final t = await writeUploadText(widget.title, widget.script);
      if (mounted) setState(() => _t = t);
    } catch (e) {
      if (mounted) setState(() => _error = e is FormatException ? e.message : '$e');
    }
  }

  Widget _piece(String label, String text) => Card(
        child: ListTile(
          title: Text(label, style: Theme.of(context).textTheme.labelLarge),
          subtitle: SelectableText(text),
          trailing: IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube upload text'), actions: [
        IconButton(icon: const Icon(Icons.refresh), tooltip: 'Write again', onPressed: _t == null && _error == null ? null : _go),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (t == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: LinearProgressIndicator()),
        if (_error != null) Padding(padding: const EdgeInsets.all(12), child: SelectableText(_error!)),
        if (t != null) ...[
          for (var i = 0; i < t.titles.length; i++) _piece('Title ${i + 1}', t.titles[i]),
          _piece('Description', t.description),
          _piece('Tags', t.tags.join(', ')),
          for (var i = 0; i < t.titlesTa.length; i++) _piece('தலைப்பு ${i + 1}', t.titlesTa[i]),
          if (t.descriptionTa.isNotEmpty) _piece('விளக்கம்', t.descriptionTa),
          if (t.shortTitle.isNotEmpty) _piece('Short title', t.shortTitle),
        ],
      ]),
    );
  }
}
