// On-device test screen for Stage 4 (voice via Android's built-in TTS).
// Lets you pick an installed engine (Google's, Hear2Read, etc.), a
// language, and a voice, then actually hear it speak a sample sentence --
// right here, no backend, no network, no Termux.

import 'package:flutter/material.dart';
import 'local_tts.dart';

class LocalTtsProbeScreen extends StatefulWidget {
  const LocalTtsProbeScreen({super.key});

  @override
  State<LocalTtsProbeScreen> createState() => _LocalTtsProbeScreenState();
}

class _LocalTtsProbeScreenState extends State<LocalTtsProbeScreen> {
  final LocalTts _tts = LocalTts();

  List<TtsEngineInfo> _engines = [];
  List<TtsVoiceInfo> _voices = [];
  String? _selectedEngine;
  String _selectedLanguage = 'ta';
  TtsVoiceInfo? _selectedVoice;
  bool _loading = true;
  String _note = '';

  static const _languages = {
    'ta': 'Tamil', 'en': 'English', 'hi': 'Hindi',
    'ml': 'Malayalam', 'te': 'Telugu', 'kn': 'Kannada',
  };

  @override
  void initState() {
    super.initState();
    _loadEngines();
  }

  Future<void> _loadEngines() async {
    setState(() => _loading = true);
    final engines = await _tts.listEngines();
    setState(() {
      _engines = engines;
      _selectedEngine = engines.isNotEmpty ? engines.first.name : null;
      _loading = false;
      _note = engines.isEmpty
          ? 'No installed TTS engines found (or not on Android). '
            'This only works on a real Android phone.'
          : '';
    });
    if (_selectedEngine != null) await _onEngineChanged(_selectedEngine!);
  }

  Future<void> _onEngineChanged(String engine) async {
    setState(() {
      _selectedEngine = engine;
      _voices = [];
      _selectedVoice = null;
    });
    await _tts.useEngine(engine);
    await _onLanguageChanged(_selectedLanguage);
  }

  Future<void> _onLanguageChanged(String lang) async {
    setState(() {
      _selectedLanguage = lang;
      _selectedVoice = null;
    });
    final voices = await _tts.listVoices(languagePrefix: lang);
    setState(() {
      _voices = voices;
      _selectedVoice = voices.isNotEmpty ? voices.first : null;
      _note = voices.isEmpty
          ? 'This engine has no $_selectedLanguage voice installed. '
            'Try a different engine, or install the language in '
            'Settings > Text-to-speech output.'
          : '';
    });
  }

  Future<void> _speak() async {
    final voice = _selectedVoice;
    final sample = sampleTextByLanguage[_selectedLanguage] ?? '';
    if (voice != null) await _tts.useVoice(voice);
    await _tts.speak(sample);
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Voice test (no Termux, no backend)')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Picks from whichever TTS engines are installed on '
                    'this phone -- Google\'s, Hear2Read, or any other -- and '
                    'speaks right here so you can judge it yourself.'),
                const SizedBox(height: 16),
                const Text('Engine', style: TextStyle(fontWeight: FontWeight.bold)),
                if (_engines.isEmpty)
                  const Text('(none found)')
                else
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _selectedEngine,
                    items: _engines
                        .map((e) => DropdownMenuItem(value: e.name, child: Text(e.name)))
                        .toList(),
                    onChanged: (v) => v != null ? _onEngineChanged(v) : null,
                  ),
                const SizedBox(height: 16),
                const Text('Language', style: TextStyle(fontWeight: FontWeight.bold)),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedLanguage,
                  items: _languages.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) => v != null ? _onLanguageChanged(v) : null,
                ),
                const SizedBox(height: 16),
                const Text('Voice', style: TextStyle(fontWeight: FontWeight.bold)),
                if (_voices.isEmpty)
                  const Text('(none for this engine/language)')
                else
                  DropdownButton<TtsVoiceInfo>(
                    isExpanded: true,
                    value: _selectedVoice,
                    items: _voices
                        .map((v) => DropdownMenuItem(
                            value: v, child: Text('${v.name} (${v.locale})')))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedVoice = v),
                  ),
                if (_note.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(_note, style: const TextStyle(color: Colors.orange)),
                ],
                const SizedBox(height: 24),
                Center(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Speak sample sentence'),
                    onPressed: _selectedVoice == null ? null : _speak,
                  ),
                ),
              ]),
            ),
    );
  }
}
