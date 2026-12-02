import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'character_avatars.dart';
import 'character_profile.dart';
import 'character_photo.dart';
import 'character_repository.dart';

const _bg = Color(0xFF101014);
const _panel = Color(0xFF1B1B22);
const _gold = Color(0xFFD6AD62);
const _muted = Color(0xFF96949E);

class CharacterStudioScreen extends StatefulWidget {
  const CharacterStudioScreen({
    super.key,
    this.repository,
    this.onCharacterSaved,
    this.seedSamplesForTesting = true,
  });

  @visibleForTesting
  final CharacterRepository? repository;
  final void Function(CharacterProfile profile)? onCharacterSaved;
  @visibleForTesting
  final bool seedSamplesForTesting;

  @override
  State<CharacterStudioScreen> createState() => _CharacterStudioScreenState();
}

class _CharacterStudioScreenState extends State<CharacterStudioScreen> {
  late final CharacterRepository _repository =
      widget.repository ?? CharacterRepository();
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{
    'name': TextEditingController(),
    'age': TextEditingController(),
    'storyRole': TextEditingController(),
    'personality': TextEditingController(),
    'appearance': TextEditingController(),
    'faceDetails': TextEditingController(),
    'hairstyle': TextEditingController(),
    'clothing': TextEditingController(),
    'voiceDescription': TextEditingController(),
    'background': TextEditingController(),
    'motivations': TextEditingController(),
    'goals': TextEditingController(),
    'characterArc': TextEditingController(),
    'relationships': TextEditingController(),
    'dialogueStyle': TextEditingController(),
    'costumeVariations': TextEditingController(),
    'expressionReferences': TextEditingController(),
    'continuityNotes': TextEditingController(),
  };

  List<CharacterProfile> _characters = [];
  CharacterProfile? _editing;
  String _genderPresentation = 'Feminine';
  // Existing photo paths from the profile being edited (can be removed).
  List<String> _existingPhotoPaths = [];
  // Existing photos the user removed in this edit session.
  List<String> _removedPhotoPaths = [];
  // New photo file paths chosen but not yet copied to the repository.
  List<String> _pendingPhotoPaths = [];
  String? _errorMessage;
  String? _successMessage;
  bool _loading = true;
  bool _saving = false;
  bool _showEditor = false;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    try {
      var characters = await _repository.loadAll();
      if (characters.isEmpty && widget.seedSamplesForTesting) {
        // Seed sample characters on first run (or after all are deleted).
        for (final sample in kSampleCharacters) {
          await _repository.save(sample);
        }
        characters = await _repository.loadAll();
      }
      if (mounted) setState(() => _characters = characters);
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not load the saved character library.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startNew() {
    _editing = null;
    _existingPhotoPaths = [];
    _removedPhotoPaths = [];
    _pendingPhotoPaths = [];
    for (final controller in _controllers.values) {
      controller.clear();
    }
    setState(() {
      _genderPresentation = 'Feminine';
      _errorMessage = null;
      _successMessage = null;
      _showEditor = true;
    });
  }

  void _edit(CharacterProfile profile) {
    _editing = profile;
    _existingPhotoPaths = [...profile.referencePhotoPaths];
    _removedPhotoPaths = [];
    _pendingPhotoPaths = [];
    for (final entry in _controllers.entries) {
      entry.value.text = switch (entry.key) {
        'name' => profile.name,
        'age' => profile.age,
        'storyRole' => profile.storyRole,
        'personality' => profile.personality,
        'appearance' => profile.appearance,
        'faceDetails' => profile.faceDetails,
        'hairstyle' => profile.hairstyle,
        'clothing' => profile.clothing,
        'voiceDescription' => profile.voiceDescription,
        'background' => profile.background,
        'motivations' => profile.motivations,
        'goals' => profile.goals,
        'characterArc' => profile.characterArc,
        'relationships' => profile.relationships,
        'dialogueStyle' => profile.dialogueStyle,
        'costumeVariations' => profile.costumeVariations,
        'expressionReferences' => profile.expressionReferences,
        'continuityNotes' => profile.continuityNotes,
        _ => '',
      };
    }
    setState(() {
      _genderPresentation = profile.genderPresentation;
      _errorMessage = null;
      _successMessage = null;
      _showEditor = true;
    });
  }

  Future<void> _addPhoto() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      final path = files.isEmpty ? null : files.single.path;
      if (path != null && mounted) {
        setState(() => _pendingPhotoPaths = [..._pendingPhotoPaths, path]);
      } else if (files.isNotEmpty && mounted) {
        setState(() {
          _errorMessage =
              'Reference photo storage is currently supported on Windows and Android.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not open the image picker.');
      }
    }
  }

  void _removeExistingPhoto(String path) {
    setState(() {
      _existingPhotoPaths = _existingPhotoPaths.where((p) => p != path).toList();
      _removedPhotoPaths = [..._removedPhotoPaths, path];
    });
  }

  void _removePendingPhoto(String path) {
    setState(() {
      _pendingPhotoPaths = _pendingPhotoPaths.where((p) => p != path).toList();
    });
  }

  Future<void> _saveCharacter() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _errorMessage =
            'Please complete the required fields highlighted below.';
      });
      _message('Please complete all required fields before saving.');
      return;
    }

    final existing = _editing;
    final name = _value('name');
    final age = _value('age');
    final genderPresentation = _genderPresentation;
    final storyRole = _value('storyRole');
    final personality = _value('personality');
    final appearance = _value('appearance');
    final faceDetails = _value('faceDetails');
    final hairstyle = _value('hairstyle');
    final clothing = _value('clothing');
    final voiceDescription = _value('voiceDescription');
    final background = _value('background');
    final motivations = _value('motivations');
    final goals = _value('goals');
    final characterArc = _value('characterArc');
    final relationships = _value('relationships');
    final dialogueStyle = _value('dialogueStyle');
    final costumeVariations = _value('costumeVariations');
    final expressionReferences = _value('expressionReferences');
    final continuityNotes = _value('continuityNotes');
    final pendingPaths = [..._pendingPhotoPaths];
    final existingPaths = [..._existingPhotoPaths];
    final removedPaths = [..._removedPhotoPaths];

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    String? photoOwnerId;
    final List<String> stagedPhotoPaths = [];
    try {
      final id = existing?.id ?? await _repository.createId();
      photoOwnerId = id;

      // Copy newly added photos to the repository.
      final savedPendingPaths = <String>[];
      for (final sourcePath in pendingPaths) {
        final savedPath = await _repository.saveReferencePhoto(id, sourcePath);
        savedPendingPaths.add(savedPath);
        stagedPhotoPaths.add(savedPath);
      }

      final allPhotoPaths = [...existingPaths, ...savedPendingPaths];
      final primaryPhoto = allPhotoPaths.isNotEmpty ? allPhotoPaths.first : null;
      final additional = allPhotoPaths.length > 1
          ? allPhotoPaths.sublist(1)
          : const <String>[];

      final profile = CharacterProfile(
        id: id,
        name: name,
        age: age,
        genderPresentation: genderPresentation,
        storyRole: storyRole,
        personality: personality,
        appearance: appearance,
        faceDetails: faceDetails,
        hairstyle: hairstyle,
        clothing: clothing,
        voiceDescription: voiceDescription,
        background: background,
        referencePhotoPath: primaryPhoto,
        additionalPhotoPaths: additional,
        motivations: motivations,
        goals: goals,
        characterArc: characterArc,
        relationships: relationships,
        dialogueStyle: dialogueStyle,
        costumeVariations: costumeVariations,
        expressionReferences: expressionReferences,
        continuityNotes: continuityNotes,
        tag: existing?.tag ?? '',
      );
      await _repository.save(profile);
      stagedPhotoPaths.clear();
      widget.onCharacterSaved?.call(profile);
      // Remove photos the user explicitly deleted in this edit session.
      for (final path in removedPaths) {
        try {
          await _repository.deleteReferencePhoto(id, path);
        } catch (error, stackTrace) {
          debugPrint('Could not remove a character photo: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      if (!mounted) return;
      setState(() {
        final index = _characters.indexWhere((item) => item.id == profile.id);
        if (index == -1) {
          _characters = [profile, ..._characters];
        } else {
          _characters = [..._characters]..[index] = profile;
        }
        _showEditor = false;
        _editing = null;
        _errorMessage = null;
        _successMessage = 'Character saved to your library.';
      });
      _message('Character saved to your library.');
    } catch (error, stackTrace) {
      debugPrint('Could not save character profile: $error\n$stackTrace');
      if (stagedPhotoPaths.isNotEmpty && photoOwnerId != null) {
        for (final path in stagedPhotoPaths) {
          try {
            await _repository.deleteReferencePhoto(photoOwnerId, path);
          } catch (cleanupError, cleanupStackTrace) {
            debugPrint(
              'Could not remove an uncommitted character photo: $cleanupError',
            );
            debugPrintStack(stackTrace: cleanupStackTrace);
          }
        }
      }
      if (mounted) {
        const message =
            'Could not save this character. Check available storage and try again.';
        setState(() {
          _successMessage = null;
          _errorMessage = '$message Details: $error';
        });
        _message(message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _value(String key) => _controllers[key]!.text.trim();

  Future<void> _delete(CharacterProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Delete character?'),
        content: Text(
          '“${profile.name}” and its saved reference photo will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.delete(profile.id);
      if (mounted) {
        setState(
          () => _characters.removeWhere((item) => item.id == profile.id),
        );
        _message('Character deleted.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not delete this character.');
      }
    }
  }

  Future<void> _reuse(CharacterProfile source) async {
    try {
      final copy = CharacterProfile(
        id: await _repository.createId(),
        name: '${source.name} (Copy)',
        age: source.age,
        genderPresentation: source.genderPresentation,
        storyRole: source.storyRole,
        personality: source.personality,
        appearance: source.appearance,
        faceDetails: source.faceDetails,
        hairstyle: source.hairstyle,
        clothing: source.clothing,
        voiceDescription: source.voiceDescription,
        background: source.background,
        motivations: source.motivations,
        goals: source.goals,
        characterArc: source.characterArc,
        relationships: source.relationships,
        dialogueStyle: source.dialogueStyle,
        costumeVariations: source.costumeVariations,
        expressionReferences: source.expressionReferences,
        continuityNotes: source.continuityNotes,
      );
      await _repository.save(copy);
      if (mounted) {
        setState(() => _characters.insert(0, copy));
        _message('Reusable copy added. Edit it to make it your own.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not create a reusable copy.');
      }
    }
  }

  void _view(CharacterProfile profile) {
    showDialog<void>(
      context: context,
      builder: (context) => _CharacterDetailsDialog(
        profile: profile,
        onEdit: () {
          Navigator.pop(context);
          _edit(profile);
        },
        onReuse: () {
          Navigator.pop(context);
          _reuse(profile);
        },
      ),
    );
  }

  void _message(String message) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        toolbarHeight: 44,
        foregroundColor: Colors.white,
        title: const Text('Character Studio'),
        actions: [
          if (_showEditor)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                key: const ValueKey('character-save-action'),
                onPressed: _saving ? null : _saveCharacter,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 16),
                label: Text(
                  _saving ? 'SAVING PROFILE…' : 'SAVE CHARACTER PROFILE',
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                onPressed: _startNew,
                icon: const Icon(Icons.add),
                label: const Text('New Character'),
              ),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: _showEditor ? _buildEditor() : _buildLibrary(),
        ),
      ),
    ),
  );

  Widget _buildLibrary() => _loading
      ? const Center(child: CircularProgressIndicator(color: _gold))
      : Column(
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF2A2A34))),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'CHARACTER LIBRARY',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 10,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${_characters.length} profiles',
                    style: const TextStyle(fontSize: 10, color: _muted),
                  ),
                ],
              ),
            ),
            if (_errorMessage != null) _errorBanner(_errorMessage!),
            if (_successMessage != null) _successBanner(_successMessage!),
            Expanded(
              child: _characters.isEmpty
                  ? _emptyState()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount = constraints.maxWidth >= 900
                            ? 3
                            : constraints.maxWidth >= 600
                            ? 2
                            : 1;
                        return GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisExtent: 112,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                          itemCount: _characters.length,
                          itemBuilder: (context, index) =>
                              _characterCard(_characters[index]),
                        );
                      },
                    ),
            ),
          ],
        );

  Widget _emptyState() => Container(
    padding: const EdgeInsets.all(32),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _gold.withValues(alpha: .22)),
    ),
    child: Column(
      children: [
        const Icon(Icons.person_search_rounded, color: _gold, size: 42),
        const SizedBox(height: 14),
        const Text(
          'Your cast starts here',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        const Text(
          'Create a detailed profile, then reuse it across your movie workflow.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _startNew,
          icon: const Icon(Icons.add),
          label: const Text('Create your first character'),
        ),
      ],
    ),
  );

  Widget _characterCard(CharacterProfile profile) => Card(
    color: _panel,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: BorderSide(color: Colors.white.withValues(alpha: .07)),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      leading: profile.tag == 'Sample'
          ? characterAvatar(profile, size: 48)
          : _photoAvatar(profile.referencePhotoPath),
      title: Text(
        profile.name,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '${profile.storyRole}  •  ${profile.age}  •  ${profile.personality}\n${profile.appearance}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted),
        ),
      ),
      isThreeLine: true,
      onTap: () => _view(profile),
      trailing: PopupMenuButton<String>(
        onSelected: (action) {
          switch (action) {
            case 'view':
              _view(profile);
            case 'edit':
              _edit(profile);
            case 'reuse':
              _reuse(profile);
            case 'delete':
              _delete(profile);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'view', child: Text('View profile')),
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'reuse', child: Text('Create reusable copy')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    ),
  );

  Widget _buildEditor() => Form(
    key: _formKey,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: _saving
                    ? null
                    : () => setState(() => _showEditor = false),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _eyebrow(
                  _editing == null
                      ? 'NEW CHARACTER PROFILE'
                      : 'EDIT CHARACTER PROFILE',
                ),
              ),
            ],
          ),
          const Text(
            'Design the character.',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'These details create reusable text for visual development. No image is generated.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 20),
          _section('IDENTITY', Icons.badge_outlined),
          _field('name', 'Character name', required: true),
          _field('age', 'Age', required: true, hint: 'e.g. 34'),
          _selectGender(),
          _field(
            'storyRole',
            'Story role',
            required: true,
            hint: 'e.g. reluctant detective, mentor, antagonist',
          ),
          _field(
            'personality',
            'Personality',
            required: true,
            hint: 'Traits, motivations, contradictions',
          ),
          _section('VISUAL DESIGN', Icons.face_retouching_natural),
          _field(
            'appearance',
            'Appearance',
            required: true,
            lines: 3,
            hint: 'Build, posture, distinguishing features',
          ),
          _field(
            'faceDetails',
            'Face details',
            required: true,
            hint: 'Face shape, eyes, complexion, marks',
          ),
          _field(
            'hairstyle',
            'Hairstyle',
            required: true,
            hint: 'Cut, color, texture, styling',
          ),
          _field(
            'clothing',
            'Clothing',
            required: true,
            lines: 2,
            hint: 'Signature outfit, fabrics, colors, accessories',
          ),
          _photoPicker(),
          _section('PERFORMANCE & STORY', Icons.theater_comedy_outlined),
          _field(
            'voiceDescription',
            'Voice description',
            required: true,
            hint: 'Pitch, cadence, accent, vocal quality',
          ),
          _field(
            'background',
            'Background',
            required: true,
            lines: 4,
            hint: 'History, goals, relationships, defining events',
          ),
          _section('DEVELOPMENT & CONTINUITY', Icons.account_tree_outlined),
          _field(
            'motivations',
            'Motivations',
            lines: 3,
            hint: 'What drives decisions, fears and inner conflicts',
          ),
          _field(
            'goals',
            'Goals',
            lines: 2,
            hint: 'Immediate objective and long-term need',
          ),
          _field(
            'characterArc',
            'Character arc',
            lines: 3,
            hint: 'Starting state, change and final state',
          ),
          _field(
            'relationships',
            'Relationships',
            lines: 3,
            hint: 'Connections, tensions and alliances',
          ),
          _field(
            'dialogueStyle',
            'Dialogue style',
            hint: 'Vocabulary, rhythm, humor and habits',
          ),
          _field(
            'costumeVariations',
            'Costume variations',
            lines: 2,
            hint: 'Outfits, uniforms or signature costume changes',
          ),
          _field(
            'expressionReferences',
            'Expression references',
            lines: 2,
            hint: 'Key expressions and facial acting references',
          ),
          _field(
            'continuityNotes',
            'Continuity notes',
            lines: 3,
            hint: 'Marks, injuries, props and appearance details to preserve',
          ),
          const SizedBox(height: 10),
          if (_errorMessage != null) _errorBanner(_errorMessage!),
          const SizedBox(height: 28),
        ],
      ),
    ),
  );

  Widget _section(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        Icon(icon, color: _gold, size: 18),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: _gold,
            letterSpacing: 1.4,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );

  Widget _field(
    String key,
    String label, {
    bool required = false,
    int lines = 1,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey('character-$key'),
      controller: _controllers[key],
      enabled: !_saving,
      minLines: lines,
      maxLines: lines,
      style: const TextStyle(color: Colors.white),
      validator: required
          ? (value) =>
                (value == null || value.trim().isEmpty) ? 'Enter $label.' : null
          : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: _muted),
        hintStyle: const TextStyle(color: Colors.white38),
        filled: true,
        fillColor: _panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );

  Widget _selectGender() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      initialValue: _genderPresentation,
      dropdownColor: _panel,
      decoration: InputDecoration(
        labelText: 'Gender presentation',
        filled: true,
        fillColor: _panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items:
          const [
                'Feminine',
                'Masculine',
                'Androgynous',
                'Non-binary',
                'Unspecified',
              ]
              .map(
                (value) => DropdownMenuItem(value: value, child: Text(value)),
              )
              .toList(),
      onChanged: _saving
          ? null
          : (value) {
              if (value != null) setState(() => _genderPresentation = value);
            },
    ),
  );

  Widget _photoPicker() {
    final allPaths = [..._existingPhotoPaths, ..._pendingPhotoPaths];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (allPaths.isNotEmpty) ...[
            const Text(
              'REFERENCE PHOTOS',
              style: TextStyle(
                color: _gold,
                fontSize: 10,
                letterSpacing: 1.2,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final path in _existingPhotoPaths)
                  _photoChip(path, () => _removeExistingPhoto(path)),
                for (final path in _pendingPhotoPaths)
                  _photoChip(
                    path,
                    () => _removePendingPhoto(path),
                    isPending: true,
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: _saving ? null : _addPhoto,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Add reference photo (JPG, PNG, WEBP · max 10 MB)'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _gold,
              padding: const EdgeInsets.all(14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoChip(
    String path,
    VoidCallback onRemove, {
    bool isPending = false,
  }) {
    final filename = path.split(RegExp(r'[/\\]')).last;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isPending
            ? _gold.withValues(alpha: .10)
            : Colors.white.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isPending ? _gold.withValues(alpha: .4) : const Color(0xFF2A2A34),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_outlined, size: 14, color: isPending ? _gold : _muted),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              filename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: isPending ? _gold : Colors.white70,
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: _saving ? null : onRemove,
            borderRadius: BorderRadius.circular(10),
            child: const Icon(Icons.close, size: 14, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  Widget _photoAvatar(String? path) => characterPhoto(path);

  Widget _eyebrow(String title) => Text(
    title,
    style: const TextStyle(
      color: _gold,
      letterSpacing: 1.6,
      fontWeight: FontWeight.bold,
      fontSize: 12,
    ),
  );

  Widget _errorBanner(String message) => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.redAccent.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(message, style: const TextStyle(color: Colors.redAccent)),
  );

  Widget _successBanner(String message) => ListView(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _gold.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _gold.withValues(alpha: .3)),
        ),
        child: Text(message, style: const TextStyle(color: _gold)),
      ),
    ],
  );
}

class _CharacterDetailsDialog extends StatelessWidget {
  const _CharacterDetailsDialog({
    required this.profile,
    required this.onEdit,
    required this.onReuse,
  });

  final CharacterProfile profile;
  final VoidCallback onEdit;
  final VoidCallback onReuse;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: _panel,
    title: Text(profile.name),
    content: SizedBox(
      width: 680,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar + character sheet + 3D model (side by side)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                characterAvatar(profile, size: 80),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _detail('CHARACTER SHEET', profile.characterSheet),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .05),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .10),
                          ),
                        ),
                        child: const Text(
                          '3D model: not available yet (blocked)',
                          style: TextStyle(
                            color: _muted,
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _detail('STABLE CHARACTER ID', profile.id),
            _detail('VISUAL CHARACTER DESCRIPTION', profile.visualDescription),
            _detail('IMAGE-GENERATION PROMPT', profile.imagePrompt),
            if (profile.motivations.isNotEmpty)
              _detail('MOTIVATIONS', profile.motivations),
            if (profile.goals.isNotEmpty) _detail('GOALS', profile.goals),
            if (profile.characterArc.isNotEmpty)
              _detail('CHARACTER ARC', profile.characterArc),
            if (profile.relationships.isNotEmpty)
              _detail('RELATIONSHIPS', profile.relationships),
            if (profile.dialogueStyle.isNotEmpty)
              _detail('DIALOGUE STYLE', profile.dialogueStyle),
            if (profile.costumeVariations.isNotEmpty)
              _detail('COSTUME VARIATIONS', profile.costumeVariations),
            if (profile.expressionReferences.isNotEmpty)
              _detail('EXPRESSION REFERENCES', profile.expressionReferences),
            if (profile.continuityNotes.isNotEmpty)
              _detail('CONTINUITY NOTES', profile.continuityNotes),
            if (profile.referencePhotoPaths.isNotEmpty)
              _detail(
                'REFERENCE PHOTOS',
                profile.referencePhotoPaths.join('\n'),
              ),
            if (profile.tag.isEmpty)
              const Text(
                'These are reusable text assets; no image has been generated.',
                style: TextStyle(color: _muted),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: onReuse, child: const Text('Create reusable copy')),
      FilledButton(onPressed: onEdit, child: const Text('Edit profile')),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );

  Widget _detail(String title, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _gold,
            fontWeight: FontWeight.bold,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 5),
        SelectableText(value),
      ],
    ),
  );
}
