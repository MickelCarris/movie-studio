// Settings: the Kaggle account (for the free-GPU video render) and the
// voice (which text-to-speech engine and voice the phone uses per language).
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/app_settings.dart';
import 'core/kaggle.dart';
import 'golden_ui/branding.dart';
import 'local_tts.dart';

const languageLabels = {
  'ta': 'தமிழ் (Tamil)', 'en': 'English', 'hi': 'हिन्दी (Hindi)',
  'ml': 'മലയാളം (Malayalam)', 'te': 'తెలుగు (Telugu)', 'kn': 'ಕನ್ನಡ (Kannada)',
};

String engineLabel(String pkg) {
  const known = {
    'com.google.android.tts': 'Google Speech Services',
    'com.samsung.SMT': 'Samsung TTS',
    'com.svox.pico': 'Pico TTS',
  };
  if (known.containsKey(pkg)) return known[pkg]!;
  if (pkg.toLowerCase().contains('hear2read')) return 'Hear2Read ($pkg)';
  return pkg;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  bool _waitingForGeminiKey = false;
  final _user = TextEditingController();
  final _key = TextEditingController();
  final _gemKey = TextEditingController();
  final _gemModel = TextEditingController();
  final _hf = TextEditingController();
  final _sarvam = TextEditingController();
  final LocalTts _tts = LocalTts();
  AppSettings? _s;
  String _kaggleNote = '';
  bool _checking = false;

  List<TtsEngineInfo> _engines = [];
  String _lang = 'ta';
  List<TtsVoiceInfo> _voices = [];
  String _voiceNote = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  // Back from Google's key page: if a Gemini key was copied, fill it in.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingForGeminiKey) _pasteGeminiKey(auto: true);
  }

  Future<void> _pasteGeminiKey({bool auto = false}) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = (data?.text ?? '').trim();
    if (RegExp(r'^(AIza|AQ\.)[0-9A-Za-z_\-.]{30,}$').hasMatch(text)) {
      _waitingForGeminiKey = false;
      // a second key is added to the first (the Tamil voices use the next key
      // when one key's daily limit is used up)
      final have = (AppSettings()..geminiKey = _gemKey.text).geminiKeys;
      _gemKey.text = have.contains(text) ? have.join(', ') : [...have, text].join(', ');
      await _saveGemini();
    } else if (!auto && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No Gemini key copied yet. On Google\'s page tap "Create API key", then Copy.')));
    }
  }

  Future<void> _init() async {
    final s = await AppSettings.load();
    _user.text = s.kaggleUsername ?? '';
    _key.text = s.kaggleKey ?? '';
    _gemKey.text = s.geminiKey ?? '';
    _gemModel.text = s.geminiModel;
    _hf.text = s.hfToken ?? '';
    _sarvam.text = s.sarvamKey ?? '';
    final engines = await _tts.listEngines();
    if (!mounted) return;
    setState(() {
      _s = s;
      _engines = engines;
    });
    if (s.ttsEngine != null) await _tts.useEngine(s.ttsEngine!);
    await _loadVoices();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tts.stop();
    super.dispose();
  }

  // ── Kaggle ────────────────────────────────────────────────────────────────

  Future<void> _pickKaggleJson() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = r?.files.single.path;
    if (path == null) return;
    try {
      final d = jsonDecode(await File(path).readAsString()) as Map;
      setState(() {
        _user.text = (d['username'] ?? '').toString();
        _key.text = (d['key'] ?? '').toString();
      });
      await _saveKaggle();
    } catch (_) {
      setState(() => _kaggleNote = '❌ That file is not a kaggle.json.');
    }
  }

  Future<void> _saveKaggle() async {
    final s = _s ?? await AppSettings.load();
    s.kaggleUsername = _user.text.trim();
    s.kaggleKey = _key.text.trim();
    await s.save();
    if (!s.hasKaggle) {
      setState(() => _kaggleNote = 'Enter both the username and the API key.');
      return;
    }
    setState(() {
      _checking = true;
      _kaggleNote = 'Checking with Kaggle…';
    });
    try {
      await Kaggle(s.kaggleUsername!, s.kaggleKey!).checkAccount();
      setState(() => _kaggleNote = '✅ Kaggle account works (${s.kaggleUsername}).');
    } catch (e) {
      // Saved either way; only a refused account means the details are wrong.
      final refused = e.toString().contains('refused the account');
      setState(() => _kaggleNote = refused
          ? '❌ $e'
          : '⚠️ Saved, but the check didn\'t get through ($e). Renders may still work — try one.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  // ── Script writer ─────────────────────────────────────────────────────────

  Future<void> _setScriptEngine(String? v) async {
    if (v == null) return;
    final s = _s!;
    s.scriptEngine = v;
    s.scriptEngineChosen = true;
    await s.save();
    setState(() {});
  }

  Future<void> _pickBranding(String kind) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = r?.files.single.path;
    if (path == null) return;
    await ChannelBranding.save(kind, path);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('✅ ${ChannelBranding.labels[kind]} saved')));
    }
  }

  Future<void> _saveGemini() async {
    final s = _s!;
    s.geminiKey = _gemKey.text.trim();
    s.geminiModel = _gemModel.text.trim().isEmpty ? 'gemini-flash-latest' : _gemModel.text.trim();
    await s.save();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Gemini key saved')));
    }
  }

  Future<void> _setVoiceSource(String? v) async {
    if (v == null) return;
    _s!.voiceSource = v;
    await _s!.save();
    setState(() {});
  }

  Future<void> _saveSarvam() async {
    _s!.sarvamKey = _sarvam.text.trim();
    await _s!.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Sarvam key saved')));
  }

  Future<void> _saveHf() async {
    final t = _hf.text.trim();
    _s!.hfToken = t;
    await _s!.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t.startsWith('hf_')
            ? '✅ Hugging Face key saved'
            : '⚠️ Saved, but Hugging Face keys start with "hf_". Check it.')));
  }

  // ── Voice ─────────────────────────────────────────────────────────────────

  Future<void> _setEngine(String? pkg) async {
    final s = _s!;
    s.ttsEngine = pkg;
    s.voiceByLanguage.clear(); // voice names belong to one engine
    s.localeByLanguage.clear();
    await s.save();
    if (pkg != null) await _tts.useEngine(pkg);
    await _loadVoices();
  }

  Future<void> _loadVoices() async {
    final voices = await _tts.listVoices(languagePrefix: _lang);
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _voiceNote = voices.isEmpty
          ? 'This engine has no ${languageLabels[_lang]} voice. Pick another engine '
              '(Google Speech Services, or Hear2Read for Tamil), or download the language in '
              'Android Settings → Text-to-speech.'
          : '';
    });
  }

  Future<void> _setVoice(TtsVoiceInfo? v) async {
    final s = _s!;
    if (v == null) {
      s.voiceByLanguage.remove(_lang);
      s.localeByLanguage.remove(_lang);
    } else {
      s.voiceByLanguage[_lang] = v.name;
      s.localeByLanguage[_lang] = v.locale;
    }
    await s.save();
    setState(() {});
  }

  Future<void> _test() async {
    final s = _s!;
    final name = s.voiceByLanguage[_lang];
    TtsVoiceInfo? v;
    for (final x in _voices) {
      if (x.name == name) v = x;
    }
    v ??= _voices.isNotEmpty ? _voices.first : null;
    if (v != null) await _tts.useVoice(v);
    await _tts.speak(sampleTextByLanguage[_lang] ?? 'Hello');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text('Kaggle account (free GPU video render)',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'The same username and API key as your kaggle.json. Get them on '
                'kaggle.com → Settings → API → Create New Token.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _checking ? null : _pickKaggleJson,
                icon: const Icon(Icons.file_open),
                label: const Text('Load kaggle.json from phone'),
              ),
              TextField(
                controller: _user,
                decoration: const InputDecoration(labelText: 'Kaggle username'),
              ),
              TextField(
                controller: _key,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kaggle API key'),
              ),
              const SizedBox(height: 8),
              Row(children: [
                FilledButton(
                  onPressed: _checking ? null : _saveKaggle,
                  child: const Text('Save & check'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => launchUrl(Uri.parse('https://www.kaggle.com/settings'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Open Kaggle settings'),
                ),
              ]),
              if (_kaggleNote.isNotEmpty) Text(_kaggleNote),
              const SizedBox(height: 16),
              Text('Video model on Kaggle', style: Theme.of(context).textTheme.titleSmall),
              RadioListTile<String>(
                value: 'fast',
                groupValue: s.videoModel,
                onChanged: (v) async {
                  s.videoModel = v ?? 'fast';
                  await s.save();
                  setState(() {});
                },
                title: const Text('Fast (default) — LTX-Video'),
                subtitle: const Text('About a minute per scene once Kaggle starts. '
                    'If it fails for a scene, the slow model makes that scene instead.'),
              ),
              RadioListTile<String>(
                value: 'quality',
                groupValue: s.videoModel,
                onChanged: (v) async {
                  s.videoModel = v ?? 'quality';
                  await s.save();
                  setState(() {});
                },
                title: const Text('Best quality — CogVideoX (slow)'),
                subtitle: const Text('About 10 minutes per scene.'),
              ),
              const Text(
                'Neither changes how long Kaggle\'s waiting line ("Queued") takes.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Divider(height: 32),
              Text('AI script writer', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'Turns your story into a screenplay: characters and their looks (human, animal, '
                'bird), dialogue, locations, camera, mood, and the video prompts for Kaggle.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              RadioListTile<String>(
                value: 'gemini',
                groupValue: s.scriptEngine,
                onChanged: _setScriptEngine,
                title: const Text('Gemini (free, default) — fast, best Tamil'),
                subtitle: const Text('Google\'s free tier. About 30 seconds. Needs a free API key.'),
              ),
              RadioListTile<String>(
                value: 'kaggle',
                groupValue: s.scriptEngine,
                onChanged: _setScriptEngine,
                title: const Text('AI on Kaggle (free, uses your Kaggle account)'),
                subtitle: const Text('Open AI model (Qwen3) on your Kaggle account\'s free GPU. '
                    'Takes about 5–15 minutes.'),
              ),
              RadioListTile<String>(
                value: 'quick',
                groupValue: s.scriptEngine,
                onChanged: _setScriptEngine,
                title: const Text('Quick (no AI)'),
                subtitle: const Text('Instant, but no dialogue: your story is read out as narration '
                    '(your own "Name(Role): line" lines stay dialogue).'),
              ),
              if (s.scriptEngine == 'gemini') ...[
                TextField(
                  controller: _gemKey,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Gemini API key', helperText: 'Several keys? Separate them with commas.'),
                ),
                TextField(
                  controller: _gemModel,
                  decoration: const InputDecoration(labelText: 'Gemini model'),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  FilledButton(onPressed: _saveGemini, child: const Text('Save key')),
                  TextButton(
                    onPressed: () {
                      _waitingForGeminiKey = true;
                      launchUrl(Uri.parse('https://aistudio.google.com/apikey'),
                          mode: LaunchMode.externalApplication);
                    },
                    child: const Text('Get a free key'),
                  ),
                  TextButton(onPressed: _pasteGeminiKey, child: const Text('Paste')),
                ]),
              ],
              const Divider(height: 32),
              Text('Who speaks the lines', style: Theme.of(context).textTheme.titleMedium),
              RadioListTile<String>(
                value: 'phone',
                groupValue: s.voiceSource,
                onChanged: _setVoiceSource,
                title: const Text('Phone voices (instant)'),
                subtitle: const Text('The voices installed on this phone (below).'),
              ),
              RadioListTile<String>(
                value: 'kaggle',
                groupValue: s.voiceSource,
                onChanged: _setVoiceSource,
                title: const Text('AI voices on Kaggle — human-like (default)'),
                subtitle: const Text('Made in the same Kaggle job as the video; phone voices stay as '
                    'the backup. English films: a different real-sounding voice for every character, '
                    'with lip sync (no key needed). Tamil versions are dubbed: Sarvam AI or phone '
                    'voices, no lip sync (see below).'),
              ),
              const Divider(height: 32),
              Text('Channel intro and outro', style: Theme.of(context).textTheme.titleMedium),
              const Text('Added to every Golden Seed film made on this phone, so it is ready to upload.'),
              for (final k in ChannelBranding.kinds)
                FutureBuilder<File?>(
                  future: ChannelBranding.file(k),
                  builder: (context, snap) {
                    final has = snap.data != null;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(has ? Icons.check_circle : Icons.movie_outlined, color: has ? Colors.green : null),
                      title: Text(ChannelBranding.labels[k]!),
                      subtitle: Text(has ? 'Saved' : 'Not chosen'),
                      trailing: Wrap(children: [
                        TextButton(onPressed: () => _pickBranding(k), child: Text(has ? 'Change' : 'Choose')),
                        if (has)
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              await ChannelBranding.remove(k);
                              setState(() {});
                            }),
                      ]),
                    );
                  },
                ),
              const Divider(height: 32),
              Text('Tamil voices (Sarvam AI)', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'For Tamil dubs of your English films: real Tamil voices made in India, a different voice for '
                'every character (or the free phone voice, chosen per character on the script page). Made in '
                'a few minutes on the phone, no Kaggle. Free credits when you sign up; then about ₹2 per '
                '1,000 letters. Sign in at Sarvam with Google, create a key and paste it here.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              TextField(
                controller: _sarvam,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Sarvam API key'),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                FilledButton(onPressed: _saveSarvam, child: const Text('Save key')),
                TextButton(
                  onPressed: () => launchUrl(Uri.parse('https://indus.sarvam.ai/key-management'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Get a key'),
                ),
              ]),
              const Divider(height: 32),
              Text('Voice', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                'Voices come from the text-to-speech engines installed on this phone. '
                'They work offline.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: _engines.any((e) => e.name == s.ttsEngine) ? s.ttsEngine : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Engine'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Phone default')),
                  ..._engines.map((e) => DropdownMenuItem<String?>(
                      value: e.name, child: Text(engineLabel(e.name)))),
                ],
                onChanged: _setEngine,
              ),
              DropdownButtonFormField<String>(
                value: _lang,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Language'),
                items: languageLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _lang = v);
                  _loadVoices();
                },
              ),
              if (_voices.isNotEmpty)
                DropdownButtonFormField<String?>(
                  value: _voices.any((v) => v.name == s.voiceByLanguage[_lang])
                      ? s.voiceByLanguage[_lang]
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Narrator voice'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Automatic')),
                    ..._voices.map((v) => DropdownMenuItem<String?>(
                        value: v.name, child: Text('${v.name} (${v.locale})'))),
                  ],
                  onChanged: (name) {
                    TtsVoiceInfo? v;
                    for (final x in _voices) {
                      if (x.name == name) v = x;
                    }
                    _setVoice(v);
                  },
                ),
              if (_voices.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Male or female? Android doesn\'t tell the app, so listen to each voice and mark '
                  'it. Then men get male voices and women get female voices.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                ..._voices.map((v) => Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        IconButton(
                          icon: const Icon(Icons.play_circle_outline),
                          tooltip: 'Listen',
                          onPressed: () async {
                            await _tts.useVoice(v);
                            await _tts.speak(sampleTextByLanguage[_lang] ?? 'Hello');
                          },
                        ),
                        Expanded(
                          child: Text(v.name, style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis),
                        ),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          emptySelectionAllowed: true,
                          style: const ButtonStyle(visualDensity: VisualDensity.compact),
                          segments: const [
                            ButtonSegment(value: 'male', label: Text('M')),
                            ButtonSegment(value: 'female', label: Text('F')),
                          ],
                          selected: {if (s.voiceGender[v.name] != null) s.voiceGender[v.name]!},
                          onSelectionChanged: (sel) async {
                            if (sel.isEmpty) {
                              s.voiceGender.remove(v.name);
                            } else {
                              s.voiceGender[v.name] = sel.first;
                            }
                            await s.save();
                            setState(() {});
                          },
                        ),
                      ]),
                    )),
              ],
              if (_voiceNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(_voiceNote, style: const TextStyle(color: Colors.orange)),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _voices.isEmpty ? null : _test,
                icon: const Icon(Icons.volume_up),
                label: const Text('Test this voice'),
              ),
            ]),
    );
  }
}
