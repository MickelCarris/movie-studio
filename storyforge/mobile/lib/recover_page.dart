// Bring films back from Kaggle, e.g. after reinstalling the app: every
// render the app sent to Kaggle carries the film's scenes, characters and
// id, and Kaggle keeps its clips. The voice is made again on the phone.
import 'package:flutter/material.dart';

import 'core/app_settings.dart';
import 'core/kaggle.dart';
import 'core/project_store.dart';

class RecoverPage extends StatefulWidget {
  const RecoverPage({super.key});
  @override
  State<RecoverPage> createState() => _RecoverPageState();
}

class _RecoverPageState extends State<RecoverPage> {
  List<({String ref, String title})>? _renders;
  final Set<String> _onPhone = {};
  String _note = '';
  String? _busyRef;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      if (!(await AppSettings.load()).hasKaggle) {
        setState(() {
          _renders = [];
          _note = 'Add your Kaggle account first (Settings), then come back here.';
        });
        return;
      }
      final k = await Kaggle.fromSettings();
      final list = await k.listRenders();
      for (final p in await ProjectStore.list()) {
        _onPhone.add(Kaggle.kernelSlugFor(p.id));
      }
      setState(() {
        _renders = list;
        _note = list.isEmpty ? 'No StoryForge renders found on your Kaggle account.' : '';
      });
    } catch (e) {
      setState(() {
        _renders = [];
        _note = '❌ $e';
      });
    }
  }

  Future<void> _recover(({String ref, String title}) r) async {
    setState(() {
      _busyRef = r.ref;
      _note = 'Reading "${r.title}" from Kaggle…';
    });
    try {
      final k = await Kaggle.fromSettings();
      final job = await k.renderJob(r.ref);
      if (job == null || job['project_id'] == null || job['scenes'] is! List) {
        throw Exception('This notebook has no StoryForge film in it.');
      }
      final pid = await ProjectStore.recover(job, r.ref);
      if (mounted) Navigator.pop(context, pid);
    } catch (e) {
      setState(() {
        _busyRef = null;
        _note = '❌ $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _renders;
    return Scaffold(
      appBar: AppBar(title: const Text('Recover films from Kaggle')),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              const Text(
                'Films you rendered on Kaggle can be brought back: scenes, characters and '
                'video clips. Make the voice again after recovering.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              if (_note.isNotEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_note)),
              ...list.map((r) {
                final slug = r.ref.split('/').last;
                final already = _onPhone.contains(slug);
                return Card(
                  child: ListTile(
                    title: Text(r.title),
                    subtitle: Text(already ? 'Already on this phone' : r.ref),
                    trailing: _busyRef == r.ref
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : FilledButton(
                            onPressed: (_busyRef != null || already) ? null : () => _recover(r),
                            child: const Text('Recover'),
                          ),
                  ),
                );
              }),
            ]),
    );
  }
}
