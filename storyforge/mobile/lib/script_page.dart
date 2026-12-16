// The screenplay the script writer made: characters (kind, look, name
// badge) and every shot (who speaks, what is heard, where, camera, what we
// see, mood). Everything can be corrected here; saving rebuilds the video
// prompts Kaggle gets.
import 'dart:io';

import 'package:flutter/material.dart';

import 'core/sarvam_voices.dart';
import 'core/kaggle_voices.dart';
import 'core/app_settings.dart';
import 'core/project_store.dart';
import 'core/voice.dart';
import 'local_tts.dart';
import 'core/screenplay.dart';
import 'core/script_writer.dart';

class ScriptPage extends StatefulWidget {
  final String pid;
  const ScriptPage({super.key, required this.pid});
  @override
  State<ScriptPage> createState() => _ScriptPageState();
}

class _ScriptPageState extends State<ScriptPage> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _sp;
  bool _dirty = false;
  String? _folder;
  List<PhoneVoice> _voices = [];
  final LocalTts _tts = LocalTts();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await ProjectStore.load(widget.pid);
    _folder = (await ProjectStore.folder(widget.pid)).path;
    if (_voices.isEmpty) {
      final lang = (d['voice_language'] ?? d['language'] ?? 'en').toString();
      final s = await AppSettings.load();
      if (s.ttsEngine != null) await _tts.useEngine(s.ttsEngine!);
      _voices = await SceneVoiceMaker().voicesFor(lang);
    }
    var sp = d['screenplay'];
    if (sp is! Map) {
      sp = quickScreenplay((d['story'] ?? '').toString(), (d['language'] ?? 'en').toString());
    }
    setState(() {
      _data = d;
      _sp = Map<String, dynamic>.from(sp as Map);
    });
  }

  List<Map> get _chars => ((_sp?['characters'] as List?) ?? const []).cast<Map>();
  List<Map> get _shots => ((_sp?['shots'] as List?) ?? const []).cast<Map>();
  List<Map> get _scenes => ((_data?['scenes'] as List?) ?? const []).cast<Map>();

  Future<void> _save() async {
    await applyScreenplay(widget.pid, _sp!, (_data?['scene_engine'] ?? 'quick').toString());
    await _load();
    setState(() => _dirty = false);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('✅ Script saved. Video prompts updated.')));
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Save your changes?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('Discard')),
          FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Save')),
        ],
      ),
    );
    if (r == 'save') await _save();
    return r != null;
  }

  /// The picture Kaggle drew of this character (after a render), tap to enlarge.
  Widget? _picture(Map c) {
    final rel = c['image']?.toString();
    if (rel == null || _folder == null) return null;
    final f = File('$_folder/$rel');
    if (!f.existsSync()) return null;
    return GestureDetector(
      onTap: () => showDialog(
        context: context,
        builder: (_) => Dialog(child: Image.file(f, fit: BoxFit.contain)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.file(f, width: 48, height: 64, fit: BoxFit.cover),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: lines,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  Future<void> _editCharacter(Map c) async {
    final nameEn = TextEditingController(text: (c['name_en'] ?? '').toString());
    final species = TextEditingController(text: (c['species'] ?? '').toString());
    final look = TextEditingController(text: (c['appearance'] ?? '').toString());
    final voiceDesc = TextEditingController(text: (c['voice_desc'] ?? '').toString());
    final settings = await AppSettings.load();
    String? aiVoice = c['ai_voice']?.toString() ??
        settings.characterVoices[(c['name'] ?? '').toString().toLowerCase()];
    if (!kokoroChoices.containsKey(aiVoice)) aiVoice = null;
    String? sarvamVoice = c['sarvam_voice']?.toString();
    if (sarvamVoice != 'phone' && !sarvamChoices.containsKey(sarvamVoice)) sarvamVoice = null;
    var kind = (c['kind'] ?? 'human').toString();
    if (!['human', 'animal', 'bird', 'other'].contains(kind)) kind = 'human';
    var humanlike = c['humanlike'] != false;
    String? voiceName = c['voice_name']?.toString();
    if (!_voices.any((v) => v.name == voiceName)) voiceName = null;
    final genders = (await AppSettings.load()).voiceGender;
    var gender = (c['gender'] ?? 'unknown').toString();
    if (!['male', 'female', 'unknown'].contains(gender)) gender = 'unknown';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text((c['name'] ?? '').toString()),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: kind,
                decoration: const InputDecoration(labelText: 'Kind'),
                items: const [
                  DropdownMenuItem(value: 'human', child: Text('Human')),
                  DropdownMenuItem(value: 'animal', child: Text('Animal')),
                  DropdownMenuItem(value: 'bird', child: Text('Bird')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setD(() => kind = v ?? kind),
              ),
              DropdownButtonFormField<String>(
                value: gender,
                decoration: const InputDecoration(labelText: 'Gender'),
                items: const [
                  DropdownMenuItem(value: 'male', child: Text('Male')),
                  DropdownMenuItem(value: 'female', child: Text('Female')),
                  DropdownMenuItem(value: 'unknown', child: Text('Neutral')),
                ],
                onChanged: (v) => setD(() => gender = v ?? gender),
              ),
              if (_voices.isNotEmpty)
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      value: voiceName,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Phone voice'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Automatic')),
                        ..._voices.map((v) => DropdownMenuItem<String?>(
                              value: v.name,
                              child: Text('${v.name}'
                                  '${genders[v.name] == 'male' ? ' (M)' : genders[v.name] == 'female' ? ' (F)' : ''}'),
                            )),
                      ],
                      onChanged: (v) => setD(() => voiceName = v),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.play_circle_outline),
                    tooltip: 'Listen',
                    onPressed: () async {
                      PhoneVoice? v;
                      for (final x in _voices) {
                        if (x.name == voiceName) v = x;
                      }
                      v ??= _voices.first;
                      await _tts.useVoice(TtsVoiceInfo(v.name, v.locale));
                      await _tts.speak(sampleTextByLanguage[v.locale.split('-').first] ?? 'Hello',
                          pitch: gender == 'male' && genders[v.name] != 'male'
                              ? 0.72
                              : gender == 'female' && genders[v.name] == 'male'
                                  ? 1.25
                                  : 1.0);
                    },
                  ),
                ]),
              if (kind == 'animal' || kind == 'bird')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: humanlike,
                  onChanged: (v) => setD(() => humanlike = v),
                  title: const Text('Human-like'),
                  subtitle: const Text('Half animal, half human: walks on two legs, wears clothes'),
                ),
              const SizedBox(height: 8),
              _field(species, 'What it is (English: man, girl, tiger, crow…)'),
              _field(nameEn, 'Name on the badge (English letters)'),
              _field(look, 'Appearance (English, same in every shot)', lines: 6),
              DropdownButtonFormField<String?>(
                value: aiVoice,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'AI voice (English films)'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Automatic (by gender & age)')),
                  ...kokoroChoices.entries.map((e) =>
                      DropdownMenuItem<String?>(value: e.key, child: Text(e.value))),
                ],
                onChanged: (v) => setD(() => aiVoice = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: sarvamVoice,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tamil dub voice'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Sarvam AI, automatic (by gender & age)')),
                  const DropdownMenuItem<String?>(value: 'phone', child: Text('Phone voice (free, offline)')),
                  ...sarvamChoices.entries.map((e) =>
                      DropdownMenuItem<String?>(value: e.key, child: Text(e.value))),
                ],
                onChanged: (v) => setD(() => sarvamVoice = v),
              ),
              const SizedBox(height: 8),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      c['kind'] = kind;
      c['humanlike'] = humanlike;
      c['voice_name'] = voiceName;
      c['gender'] = gender;
      c['species'] = species.text.trim();
      c['name_en'] = nameEn.text.trim();
      c['appearance'] = look.text.trim();
      c['voice_desc'] = voiceDesc.text.trim();
      c['ai_voice'] = aiVoice;
      c['sarvam_voice'] = sarvamVoice;
      // Remember it for this character in every episode.
      final key = (c['name'] ?? '').toString().toLowerCase();
      if (key.isNotEmpty) {
        if (aiVoice != null) {
          settings.characterVoices[key] = aiVoice!;
        } else {
          settings.characterVoices.remove(key);
        }
        settings.save();
      }
      _dirty = true;
    });
  }

  Future<void> _editShot(int i) async {
    final shot = _shots[i];
    final text = TextEditingController(text: (shot['text'] ?? '').toString());
    final location = TextEditingController(text: (shot['location'] ?? '').toString());
    final camera = TextEditingController(text: (shot['camera'] ?? '').toString());
    final action = TextEditingController(text: (shot['action'] ?? '').toString());
    final emotion = TextEditingController(text: (shot['emotion'] ?? '').toString());
    final names = _chars.map((c) => (c['name'] ?? '').toString()).where((n) => n.isNotEmpty).toList();
    String? speaker = shot['speaker']?.toString();
    if (speaker != null && !names.contains(speaker)) speaker = null;
    var mood = (shot['mood'] ?? 'calm').toString();
    if (!moods.contains(mood)) mood = 'calm';
    final prompt = i < _scenes.length ? (_scenes[i]['visual_prompt'] ?? '').toString() : '';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Shot ${i + 1}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              DropdownButtonFormField<String?>(
                value: speaker,
                decoration: const InputDecoration(labelText: 'Who speaks'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Narrator')),
                  ...names.map((n) => DropdownMenuItem<String?>(value: n, child: Text(n))),
                ],
                onChanged: (v) => setD(() => speaker = v),
              ),
              const SizedBox(height: 8),
              _field(text, 'What is heard', lines: 4),
              _field(emotion, 'Expression (English)'),
              DropdownButtonFormField<String>(
                value: mood,
                decoration: const InputDecoration(labelText: 'Mood'),
                items: moods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (v) => setD(() => mood = v ?? mood),
              ),
              const SizedBox(height: 8),
              _field(location, 'Location (English)'),
              _field(camera, 'Camera (wide, medium, close-up…)'),
              _field(action, 'What we see (English)', lines: 4),
              if (prompt.isNotEmpty) ...[
                const Text('Sent to Kaggle (after saving it is rebuilt):',
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
                Text(prompt, style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok != true || text.text.trim().isEmpty) return;
    setState(() {
      shot['speaker'] = speaker;
      shot['text'] = text.text.trim();
      shot['emotion'] = emotion.text.trim();
      shot['mood'] = mood;
      shot['location'] = location.text.trim();
      shot['camera'] = camera.text.trim();
      shot['action'] = action.text.trim();
      final inShot = ((shot['characters_in_shot'] as List?) ?? <dynamic>[]).toList();
      if (speaker != null && !inShot.contains(speaker)) inShot.insert(0, speaker);
      shot['characters_in_shot'] = inShot;
      _dirty = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sp = _sp;
    return PopScope(
      canPop: !_dirty,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Script'),
          actions: [
            if (_dirty) TextButton(onPressed: _save, child: const Text('SAVE')),
          ],
        ),
        body: sp == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(12), children: [
                if ((sp['title'] ?? '').toString().isNotEmpty)
                  Text(sp['title'].toString(), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text('Characters', style: Theme.of(context).textTheme.titleMedium),
                if (_chars.isEmpty)
                  const Text('No named characters (narration only).',
                      style: TextStyle(color: Colors.grey)),
                ..._chars.map((c) => Card(
                      child: ListTile(
                        leading: _picture(c) ??
                            Icon(switch ((c['kind'] ?? '').toString()) {
                              'animal' => Icons.pets,
                              'bird' => Icons.flutter_dash,
                              _ => Icons.person,
                            }),
                        title: Text('${c['name']}'
                            '${(c['name_en'] ?? '') != c['name'] ? '  ·  badge: ${c['name_en']}' : ''}'),
                        subtitle: Text('${c['species'] ?? c['kind']} — ${c['appearance'] ?? ''}',
                            maxLines: 3, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.edit, size: 18),
                        onTap: () => _editCharacter(c),
                      ),
                    )),
                const SizedBox(height: 12),
                Text('Shots', style: Theme.of(context).textTheme.titleMedium),
                ...List.generate(_shots.length, (i) {
                  final s = _shots[i];
                  final who = s['speaker']?.toString();
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text('${i + 1}')),
                      title: Text('${who ?? 'Narrator'}: ${s['text'] ?? ''}',
                          maxLines: 3, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${s['location'] ?? ''} · ${s['time_of_day'] ?? ''} · '
                        '${s['camera'] ?? ''} · ${s['mood'] ?? ''}',
                        style: const TextStyle(fontSize: 11),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _editShot(i),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                if (_dirty)
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save),
                    label: const Text('Save script'),
                  ),
              ]),
      ),
    );
  }
}
