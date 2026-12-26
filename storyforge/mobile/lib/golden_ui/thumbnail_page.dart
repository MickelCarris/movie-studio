// Pick a moment of the finished film, type up to three words, save the thumbnail.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../golden/encoder.dart';
import '../golden/thumbnail.dart';

class ThumbnailPage extends StatefulWidget {
  final File film;
  final FfRunner ff;
  final Directory work;
  const ThumbnailPage({super.key, required this.film, required this.ff, required this.work});
  @override
  State<ThumbnailPage> createState() => _ThumbnailPageState();
}

class _ThumbnailPageState extends State<ThumbnailPage> {
  final _words = TextEditingController();
  final _stills = <File>[];
  int? _pick;
  String? _error;
  File? _saved;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.work.create(recursive: true);
      final r = await widget.ff.run(['-v', 'error', '-i', widget.film.path, '-f', 'null', '-t', '0', '-']);
      final m = RegExp(r'Duration: (\d+):(\d+):([\d.]+)').firstMatch(r.log);
      final total = m == null
          ? 60.0
          : int.parse(m.group(1)!) * 3600 + int.parse(m.group(2)!) * 60 + double.parse(m.group(3)!);
      for (var i = 0; i < 8; i++) {
        final t = total * (0.08 + 0.84 * i / 7);
        _stills.add(await filmStill(widget.ff, widget.film.path, t, '${widget.work.path}/still_$i.png'));
        if (mounted) setState(() {});
      }
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final words = thumbnailWords(_words.text);
    if (_pick == null) return;
    setState(() => _busy = true);
    try {
      final codec = await ui.instantiateImageCodec(await _stills[_pick!].readAsBytes());
      final still = (await codec.getNextFrame()).image;
      final png = await composeThumbnail(still, words);
      final out = File(widget.film.path.replaceAll(RegExp(r'\.mp4$'), ' - thumbnail.png'));
      await out.writeAsBytes(png, flush: true);
      setState(() => _saved = out);
    } catch (e) {
      setState(() => _error = 'Could not make the thumbnail: $e');
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Thumbnail')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('1. Tap the most surprising moment.'),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 16 / 9,
            children: [
              for (var i = 0; i < _stills.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _pick = i),
                  child: Container(
                    decoration: BoxDecoration(
                        border: Border.all(color: _pick == i ? Colors.amber : Colors.transparent, width: 4)),
                    child: Image.file(_stills[i], fit: BoxFit.cover),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _words,
            decoration: const InputDecoration(
                labelText: '2. Up to 3 big words', helperText: 'Short and strange works best, e.g. "WHO IS SHE?"'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || _pick == null ? null : _save,
            icon: const Icon(Icons.image),
            label: const Text('Make thumbnail'),
          ),
          if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
          if (_error != null) Padding(padding: const EdgeInsets.all(8), child: SelectableText(_error!)),
          if (_saved != null) ...[
            const SizedBox(height: 12),
            Image.file(_saved!, key: ValueKey(_saved!.lastModifiedSync())),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Share.shareXFiles([XFile(_saved!.path)]),
              icon: const Icon(Icons.share),
              label: const Text('Save / share'),
            ),
          ],
        ]),
      );
}
