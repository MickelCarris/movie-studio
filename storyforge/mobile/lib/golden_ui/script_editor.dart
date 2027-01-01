// "Change with words": tell Gemini what to change in the script in plain words
// ("make Bala funnier in scene 3", "add a scene where Kaakai finds the key").
// The new script is shown next to the old one, line by line; nothing changes
// until you tap Apply.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/app_settings.dart';

String editPrompt(String script, String change, String rules) => '''You edit scripts for "Golden Seed Stories", an animated family mystery series.
Change the script below as asked, and change NOTHING else (keep every other line exactly as it is).
Change asked: "$change"

Rules for every line you write:
$rules

Answer with ONLY the complete new script, in the same format, no comments, no markdown.

SCRIPT:
$script''';

String ideaPrompt(String idea, String rules, String cast, String before) => '''You write scripts for "Golden Seed Stories", an animated family mystery series in an Indian village (comedy, twists, mystery, a little science fiction; safe for children).
Write one complete episode from this idea: "$idea"

The cast (use them by exactly these names; never change who they are): $cast
${before.isEmpty ? '' : 'The previous episode, for continuity (do not repeat it):\n$before\n'}
How to write it:
$rules
- 5 to 8 scenes, 35 to 50 spoken lines, about 4 minutes. Every line under 18 words, simple English.
- At least one [what we see] line in every scene. Start with a hook, make people laugh, and end on a cliffhanger.
- For a scene of suspense end its SCENE line with "Dark style." There: short lines with double meanings, one person hiding something, a thought as Name (thinks): line, and [Close-up of Name's eyes] just before the truth. Use it for one or two scenes, not for all.
- Put only NEW characters in the CHARACTERS list, with sex, species, age and look.

Answer with ONLY the script, starting with TITLE:, no comments, no markdown.''';

/// Asks Gemini (free key from Settings) for the changed script.
Future<String> editWithGemini(String script, String change, String rules,
    {String? prompt, http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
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
                      {'text': prompt ?? editPrompt(script, change, rules)}
                    ]
                  }
                ],
                'generationConfig': {'temperature': 0.5},
              }))
          .timeout(Duration(minutes: attempt == 0 ? 3 : 2));
    } on TimeoutException {
      why = 'Gemini took too long';
      continue;
    }
    if (r.statusCode == 503 || r.statusCode == 500) {
      why = 'Gemini is busy';
      await wait(Duration(seconds: 15 * (attempt + 1)));
      continue;
    }
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        msg = '$msg: ${((jsonDecode(body) as Map)['error'] as Map)['message']}';
      } catch (_) {}
      throw FormatException('Gemini could not change the script ($msg).');
    }
    final parts = ((((jsonDecode(body) as Map)['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
    var text = (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join().trim();
    text = text.replaceAll(RegExp(r'^```[a-z]*\n?'), '').replaceAll(RegExp(r'\n?```$'), '').trim();
    if (!text.contains('SCENE')) {
      why = 'the answer was not a script';
      continue;
    }
    return text;
  }
  throw FormatException('Gemini could not change the script ($why). Try again later.');
}

/// Lines of [a] and [b] side by side: (old, new), null where a line was added or removed.
List<(String?, String?)> lineDiff(String a, String b) {
  final x = a.split('\n'), y = b.split('\n');
  // longest common subsequence of lines
  final n = x.length, m = y.length;
  final l = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      l[i][j] = x[i].trim() == y[j].trim() ? l[i + 1][j + 1] + 1 : (l[i + 1][j] > l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
    }
  }
  final out = <(String?, String?)>[];
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (x[i].trim() == y[j].trim()) {
      out.add((x[i], y[j]));
      i++;
      j++;
    } else if (l[i + 1][j] >= l[i][j + 1]) {
      out.add((x[i++], null));
    } else {
      out.add((null, y[j++]));
    }
  }
  while (i < n) {
    out.add((x[i++], null));
  }
  while (j < m) {
    out.add((null, y[j++]));
  }
  return out;
}

/// Shows what changed; pops with the new script when Apply is tapped.
class ScriptChangePage extends StatefulWidget {
  final String script, rules;
  final String cast, before; // for a new script: who there is, and the last episode
  const ScriptChangePage({super.key, required this.script, required this.rules, this.cast = '', this.before = ''});
  @override
  State<ScriptChangePage> createState() => _ScriptChangePageState();
}

class _ScriptChangePageState extends State<ScriptChangePage> {
  final _change = TextEditingController();
  String? _new, _error;
  bool _busy = false;
  bool get _fresh => widget.script.trim().isEmpty; // nothing yet: write a whole script from an idea

  Future<void> _ask() async {
    if (_change.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _new = null;
    });
    try {
      final t = await editWithGemini(widget.script, _change.text.trim(), widget.rules,
          prompt: _fresh ? ideaPrompt(_change.text.trim(), widget.rules, widget.cast, widget.before) : null);
      if (mounted) setState(() => _new = t);
    } catch (e) {
      if (mounted) setState(() => _error = e is FormatException ? e.message : '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final diff = _new == null ? const <(String?, String?)>[] : lineDiff(widget.script, _new!);
    final changed = diff.where((d) => d.$1 != d.$2 || d.$1 == null || d.$2 == null).length;
    return Scaffold(
      appBar: AppBar(title: Text(_fresh ? 'Write from an idea' : 'Change with words')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        TextField(
          controller: _change,
          enabled: !_busy,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(
              labelText: _fresh ? 'What is the episode about?' : 'What should change?',
              helperText: _fresh
                  ? 'e.g. "aliens come to buy murukku and Kutti hides in their ship"'
                  : 'e.g. "make Bala funnier in scene 3", "end on a bigger cliffhanger"'),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
            onPressed: _busy ? null : _ask, icon: const Icon(Icons.auto_fix_high), label: Text(_busy ? (_fresh ? 'Writing…' : 'Changing…') : 'Show me')),
        if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: SelectableText(_error!)),
        if (_new != null) ...[
          const SizedBox(height: 12),
          if (!_fresh) Text('$changed line${changed == 1 ? '' : 's'} changed. Red = removed, green = new.',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          for (final (a, b) in diff)
            if (a != null && b != null && a.trim() == b.trim())
              Text(b, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.black54))
            else ...[
              if (a != null)
                Container(
                    color: Colors.red.shade50,
                    child: Text('− $a', style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
              if (b != null)
                Container(
                    color: Colors.green.shade50,
                    child: Text('+ $b', style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
            ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton(onPressed: () => Navigator.pop(context, _new), child: const Text('Apply'))),
          ]),
        ],
      ]),
    );
  }
}
