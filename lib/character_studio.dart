import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_config.dart';
import 'character_avatars.dart';
import 'character_photo.dart';
import 'character_profile.dart';
import 'character_repository.dart';
import 'model_stage_viewer.dart';

// ── Colour constants (dark cinematic palette) ──────────────────────────────
const _bg = Color(0xFF101014);
const _panel = Color(0xFF1B1B22);
const _card = Color(0xFF20202A);
const _gold = Color(0xFFD6AD62);
const _muted = Color(0xFF96949E);
const _divider = Color(0xFF2A2A34);
const _selectedBorder = Color(0xFFD6AD62);

// ── Field list used for completeness calculation ────────────────────────────
const _completenessFields = [
  'name', 'age', 'storyRole', 'personality', 'appearance',
  'faceDetails', 'hairstyle', 'clothing', 'voiceDescription', 'background',
  'motivations', 'goals', 'characterArc', 'relationships', 'dialogueStyle',
  'costumeVariations', 'expressionReferences', 'continuityNotes',
];

int _completeness(CharacterProfile p) {
  final values = [
    p.name, p.age, p.storyRole, p.personality, p.appearance,
    p.faceDetails, p.hairstyle, p.clothing, p.voiceDescription, p.background,
    p.motivations, p.goals, p.characterArc, p.relationships, p.dialogueStyle,
    p.costumeVariations, p.expressionReferences, p.continuityNotes,
  ];
  final filled = values.where((v) => v.isNotEmpty).length;
  return (filled / values.length * 100).round();
}

// ── Screen ─────────────────────────────────────────────────────────────────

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

class _CharacterStudioScreenState extends State<CharacterStudioScreen>
    with SingleTickerProviderStateMixin {
  late final CharacterRepository _repository =
      widget.repository ?? CharacterRepository();

  // ── Library state ──
  List<CharacterProfile> _characters = [];
  bool _loading = true;
  String? _errorMessage;
  String? _successMessage;

  // ── Blender (optional 3D engine) ─────────────────────────────────────────
  bool _blenderLoading = true;
  bool _blenderAvailable = false;
  String _blenderMessage = 'Checking Blender...';
  String? _blenderVersion;
  String? _blenderPath;
  bool _blenderLaunchWorking = false;

  // ── Selection / navigation ──
  CharacterProfile? _selected;
  bool _showEditor = false;
  bool _narrowDetailOpen = false;

  // ── Roster filters ──
  String _searchQuery = '';
  String? _filterRole; // null = All

  // ── Inspector tabs ──
  late final TabController _tabController =
      TabController(length: 7, vsync: this);

  // ── Editor state ──
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{
    for (final k in _completenessFields) k: TextEditingController(),
  };
  CharacterProfile? _editing;
  String _genderPresentation = 'Feminine';
  List<String> _existingPhotoPaths = [];
  List<String> _removedPhotoPaths = [];
  List<String> _pendingPhotoPaths = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
    unawaited(_refreshBlenderStatus());
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in _controllers.values) c.dispose();
    super.dispose();
  }

  // ── Data loading ───────────────────────────────────────────────────────────

  Future<void> _loadCharacters() async {
    try {
      var characters = await _repository.loadAll();
      if (widget.seedSamplesForTesting) {
        final savedIds = characters.map((c) => c.id).toSet();
        final missing = kSampleCharacters.where((s) => !savedIds.contains(s.id)).toList();
        for (final sample in missing) {
          await _repository.save(sample);
        }
        if (missing.isNotEmpty) characters = await _repository.loadAll();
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

  // ── Blender status (optional 3D engine) ──────────────────────────────────

  Future<void> _refreshBlenderStatus() async {
    setState(() {
      _blenderLoading = true;
      _blenderMessage = 'Checking Blender...';
    });
    try {
      final response = await http
          .get(ApiConfig.blenderStatusUri)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      final body = jsonDecode(response.body);
      if (response.statusCode == 200 && body is Map<String, dynamic>) {
        setState(() {
          _blenderAvailable = body['available'] == true;
          _blenderMessage =
              body['message'] as String? ?? 'Blender status unknown.';
          _blenderVersion = body['version'] as String?;
          _blenderPath = body['path'] as String?;
          _blenderLoading = false;
        });
      } else {
        setState(() {
          _blenderAvailable = false;
          _blenderMessage = 'Could not read Blender status.';
          _blenderLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _blenderAvailable = false;
          _blenderMessage = 'Backend is unreachable.';
          _blenderLoading = false;
        });
      }
    }
  }

  Future<void> _launchBlender() async {
    if (!_blenderAvailable || _blenderLaunchWorking) return;
    setState(() => _blenderLaunchWorking = true);
    try {
      final response = await http
          .post(ApiConfig.blenderLaunchUri)
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (response.statusCode == 200) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Blender launched.')),
        );
      } else {
        final body = jsonDecode(response.body);
        final detail = body is Map<String, dynamic>
            ? (body['detail'] as String? ?? 'Blender could not start.')
            : 'Blender could not start.';
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(detail)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('The Blender launch request failed.')),
        );
      }
    } finally {
      if (mounted) setState(() => _blenderLaunchWorking = false);
    }
  }

  // ── Samples/user split ────────────────────────────────────────────────────

  /// Always returns the 4 sample profiles (saved version if edited, default otherwise).
  List<CharacterProfile> get _samples {
    final savedById = {
      for (final c in _characters.where((p) => p.tag == 'Sample')) c.id: c,
    };
    return [for (final s in kSampleCharacters) savedById[s.id] ?? s];
  }

  List<CharacterProfile> get _userChars =>
      _characters.where((p) => p.tag != 'Sample').toList();

  List<String> get _missingSampleIds {
    final savedIds = _characters.where((p) => p.tag == 'Sample').map((p) => p.id).toSet();
    return kSampleCharacters
        .where((s) => !savedIds.contains(s.id))
        .map((s) => s.id)
        .toList();
  }

  Future<void> _restoreSamples() async {
    final savedIds = _characters.where((p) => p.tag == 'Sample').map((p) => p.id).toSet();
    for (final sample in kSampleCharacters) {
      if (!savedIds.contains(sample.id)) {
        await _repository.save(sample);
      }
    }
    final updated = await _repository.loadAll();
    if (mounted) {
      setState(() => _characters = updated);
      _message('Sample characters restored.');
    }
  }

  // ── Filtered roster list ───────────────────────────────────────────────────

  List<CharacterProfile> get _filtered {
    var list = _characters;
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list
          .where(
            (p) =>
                p.name.toLowerCase().contains(q) ||
                p.storyRole.toLowerCase().contains(q),
          )
          .toList();
    }
    if (_filterRole != null) {
      if (_filterRole == 'Sample') {
        list = list.where((p) => p.tag == 'Sample').toList();
      } else {
        list = list
            .where(
              (p) =>
                  p.storyRole.toLowerCase().contains(
                    _filterRole!.toLowerCase(),
                  ),
            )
            .toList();
      }
    }
    return list;
  }

  List<String> get _rosterRoleChips {
    final roles = _characters.map((p) => p.storyRole).where((r) => r.isNotEmpty).toSet().take(4).toList();
    return roles;
  }

  // ── CRUD operations ────────────────────────────────────────────────────────

  void _startNew() {
    _editing = null;
    _existingPhotoPaths = [];
    _removedPhotoPaths = [];
    _pendingPhotoPaths = [];
    for (final c in _controllers.values) c.clear();
    setState(() {
      _genderPresentation = 'Feminine';
      _errorMessage = null;
      _successMessage = null;
      _showEditor = true;
    });
  }

  void _openEditor(CharacterProfile profile) {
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

  // Keep old name for compatibility with tests that call _edit via PopupMenu.
  void _edit(CharacterProfile profile) => _openEditor(profile);

  /// Fill the new-character form from a [preset] so the user can edit it into
  /// their own character before saving.
  void _applyPreset(CharacterProfile preset) {
    final p = preset;
    _controllers['name']!.text = p.name;
    _controllers['age']!.text = p.age;
    _controllers['storyRole']!.text = p.storyRole;
    _controllers['personality']!.text = p.personality;
    _controllers['appearance']!.text = p.appearance;
    _controllers['faceDetails']!.text = p.faceDetails;
    _controllers['hairstyle']!.text = p.hairstyle;
    _controllers['clothing']!.text = p.clothing;
    _controllers['voiceDescription']!.text = p.voiceDescription;
    _controllers['background']!.text = p.background;
    _controllers['motivations']!.text = p.motivations;
    _controllers['goals']!.text = p.goals;
    _controllers['characterArc']!.text = p.characterArc;
    _controllers['relationships']!.text = p.relationships;
    _controllers['dialogueStyle']!.text = p.dialogueStyle;
    _controllers['costumeVariations']!.text = p.costumeVariations;
    _controllers['expressionReferences']!.text = p.expressionReferences;
    _controllers['continuityNotes']!.text = p.continuityNotes;
    setState(() {
      _genderPresentation = p.genderPresentation;
      _errorMessage = null;
    });
  }

  Future<void> _saveCharacter() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _errorMessage = 'Please complete the required fields highlighted below.';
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
        _selected = profile;
        _showEditor = false;
        _narrowDetailOpen = false;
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
          } catch (_) {}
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
          '"${profile.name}" and its saved reference photo will be deleted.',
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
        setState(() {
          _characters.removeWhere((item) => item.id == profile.id);
          if (_selected?.id == profile.id) _selected = null;
          _narrowDetailOpen = false;
        });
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
        setState(() {
          _characters.insert(0, copy);
          _selected = copy;
        });
        _message('Reusable copy added. Edit it to make it your own.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not create a reusable copy.');
      }
    }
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

  void _select(CharacterProfile profile) {
    setState(() {
      _selected = profile;
      _narrowDetailOpen = true;
    });
  }

  void _message(String message) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(),
      body: _showEditor ? _buildEditor() : _buildWorkspace(),
    ),
  );

  PreferredSizeWidget _buildAppBar() {
    final sel = _selected;
    return AppBar(
      backgroundColor: _bg,
      foregroundColor: Colors.white,
      toolbarHeight: 52,
      elevation: 0,
      title: const Text(
        'CHARACTER STUDIO',
        style: TextStyle(
          color: _gold,
          fontSize: 11,
          letterSpacing: 1.6,
          fontWeight: FontWeight.bold,
        ),
      ),
      actions: [
        if (sel != null) ...[
          _completenessChip(sel),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: () => _reuse(sel),
            icon: const Icon(Icons.copy_outlined, size: 15),
            label: const Text('Duplicate'),
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
          ),
          TextButton.icon(
            onPressed: () => _delete(sel),
            icon: const Icon(Icons.delete_outline, size: 15),
            label: const Text('Delete'),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
          ),
          const SizedBox(width: 4),
        ],
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton.icon(
            onPressed: _startNew,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New Character'),
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _completenessChip(CharacterProfile profile) {
    final pct = _completeness(profile);
    return Tooltip(
      message: '$pct% of fields filled',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              child: LinearProgressIndicator(
                value: pct / 100,
                backgroundColor: _divider,
                valueColor: const AlwaysStoppedAnimation<Color>(_gold),
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$pct%',
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
        ),
      ),
    );
  }

  // ── Workspace (3-col or narrow) ────────────────────────────────────────────

  Widget _buildWorkspace() => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 900) {
        return _build3Column(constraints.maxWidth);
      }
      return _buildNarrow();
    },
  );

  Widget _build3Column(double totalWidth) {
    const leftW = 280.0;
    const rightW = 360.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: leftW, child: _buildRosterPanel()),
        const VerticalDivider(width: 1, color: _divider),
        Expanded(child: _buildStagePanel()),
        const VerticalDivider(width: 1, color: _divider),
        SizedBox(width: rightW, child: _buildInspectorPanel()),
      ],
    );
  }

  Widget _buildNarrow() {
    if (_narrowDetailOpen && _selected != null) {
      return _buildNarrowDetail(_selected!);
    }
    return _buildRosterPanel();
  }

  // ── Roster panel ───────────────────────────────────────────────────────────

  Widget _buildRosterPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _rosterHeader(),
      _searchBar(),
      _filterChips(),
      if (_loading)
        const Expanded(
          child: Center(child: CircularProgressIndicator(color: _gold)),
        )
      else if (_errorMessage != null && _characters.isEmpty)
        Expanded(child: Center(child: _errorBanner(_errorMessage!)))
      else
        Expanded(child: _rosterList()),
    ],
  );

  Widget _rosterHeader() {
    final missingCount = _missingSampleIds.length;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _divider)),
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
          if (missingCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton(
                key: const Key('restoreSamples'),
                onPressed: _restoreSamples,
                style: TextButton.styleFrom(
                  foregroundColor: _gold,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Restore samples', style: TextStyle(fontSize: 11)),
              ),
            ),
          Text(
            '${_characters.length}',
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
    child: TextField(
      onChanged: (v) => setState(() => _searchQuery = v),
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        hintText: 'Search characters…',
        hintStyle: const TextStyle(color: _muted, fontSize: 13),
        prefixIcon: const Icon(Icons.search, color: _muted, size: 16),
        filled: true,
        fillColor: _card,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _gold),
        ),
      ),
    ),
  );

  Widget _filterChips() {
    final chips = ['Sample', ..._rosterRoleChips];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          _filterChip(null, 'All'),
          for (final chip in chips) _filterChip(chip, chip),
        ],
      ),
    );
  }

  Widget _filterChip(String? value, String label) {
    final selected = _filterRole == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => setState(() => _filterRole = selected ? null : value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? _gold.withValues(alpha: .18) : _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _gold : _divider,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: selected ? _gold : _muted,
              fontWeight:
                  selected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Widget _rosterList() {
    final hasFilter = _searchQuery.isNotEmpty || _filterRole != null;

    if (hasFilter) {
      final profiles = _filtered;
      if (profiles.isEmpty) {
        return const Center(
          child: Text(
            'No characters match the filter.',
            style: TextStyle(color: _muted),
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 4),
        children: [
          if (_successMessage != null) _successBanner(_successMessage!),
          for (final p in profiles) _characterCard(p),
        ],
      );
    }

    // No filter: show SAMPLES section always, then MY CHARACTERS section.
    final userChars = _userChars;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        if (_successMessage != null) _successBanner(_successMessage!),
        _sectionLabel('SAMPLES', count: 4),
        for (final p in _samples) _characterCard(p),
        if (userChars.isNotEmpty) ...[
          _sectionLabel('MY CHARACTERS', count: userChars.length),
          for (final p in userChars) _characterCard(p),
        ] else
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: OutlinedButton.icon(
              onPressed: _startNew,
              icon: const Icon(Icons.add, size: 14),
              label: const Text('Create your first character'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _gold,
                side: const BorderSide(color: _gold),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionLabel(String label, {required int count}) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
    child: Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _muted,
            fontSize: 9,
            letterSpacing: 1.3,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$count',
          style: const TextStyle(fontSize: 9, color: _muted),
        ),
      ],
    ),
  );

  Widget _characterCard(CharacterProfile profile) {
    final isSelected = _selected?.id == profile.id;
    return Card(
      color: isSelected ? _gold.withValues(alpha: .08) : _card,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? _selectedBorder.withValues(alpha: .5) : _divider,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => _select(profile),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: profile.tag == 'Sample'
                    ? characterAvatar(profile, size: 40)
                    : _photoAvatar(profile.referencePhotoPath),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      profile.storyRole,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                iconSize: 16,
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      _edit(profile);
                    case 'reuse':
                      _reuse(profile);
                    case 'delete':
                      _delete(profile);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'reuse',
                    child: Text('Create reusable copy'),
                  ),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Stage panel (centre, wide) ─────────────────────────────────────────────

  Widget _buildStagePanel() {
    final profile = _selected;
    if (profile == null) {
      return const Center(
        child: Text(
          'Select a character to see them on stage.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: Container(
            color: _bg,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Large avatar / photo / 3-D model
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: profile.modelAsset.isNotEmpty
                      ? Stack(
                          key: ValueKey('model-${profile.id}'),
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 220,
                              height: 220,
                              child: ModelStageViewer(
                                assetPath: profile.modelAsset,
                                fallback: characterAvatar(profile, size: 220),
                              ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'Placeholder model',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: Colors.white60,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : profile.tag == 'Sample'
                          ? SizedBox(
                              key: ValueKey(profile.id),
                              child: characterAvatar(profile, size: 220),
                            )
                          : _largePhotoAvatar(
                              profile.referencePhotoPath,
                              key: ValueKey(profile.id),
                            ),
                ),
                // Name + role overlay at bottom
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          _bg.withValues(alpha: 0),
                          _bg.withValues(alpha: .95),
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          profile.storyRole,
                          style: const TextStyle(
                            color: _gold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _largePhotoAvatar(String? path, {Key? key}) => SizedBox(
    key: key,
    width: 200,
    height: 200,
    child: characterPhoto(path),
  );

  // ── Inspector panel (right, wide) ─────────────────────────────────────────

  Widget _buildInspectorPanel() {
    final profile = _selected;
    if (profile == null) {
      return const Center(
        child: Text('Select a character.', style: TextStyle(color: _muted)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inspectorHeader(profile),
        _inspectorTabs(),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _tabProfile(profile),
              _tabLook(profile),
              _tabVoice(profile),
              _tabStory(profile),
              _tabScenes(profile),
              _tabSheet(profile),
              _tabBlender(profile),
            ],
          ),
        ),
      ],
    );
  }

  Widget _inspectorHeader(CharacterProfile profile) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _divider)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            profile.name,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: () => _openEditor(profile),
          style: TextButton.styleFrom(
            foregroundColor: _gold,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          ),
          child: const Text('Edit profile', style: TextStyle(fontSize: 12)),
        ),
      ],
    ),
  );

  Widget _inspectorTabs() => TabBar(
    controller: _tabController,
    isScrollable: true,
    tabAlignment: TabAlignment.start,
    indicatorColor: _gold,
    labelColor: _gold,
    unselectedLabelColor: _muted,
    indicatorSize: TabBarIndicatorSize.label,
    labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
    dividerColor: _divider,
    tabs: const [
      Tab(text: 'Profile'),
      Tab(text: 'Look'),
      Tab(text: 'Voice'),
      Tab(text: 'Story'),
      Tab(text: 'Scenes'),
      Tab(text: 'Sheet'),
      Tab(text: '3D'),
    ],
  );

  Widget _tabProfile(CharacterProfile p) => _infoTab([
    _infoRow('Age', p.age),
    _infoRow('Gender', p.genderPresentation),
    _infoRow('Role', p.storyRole),
    _infoRow('Personality', p.personality),
  ]);

  Widget _tabLook(CharacterProfile p) => _infoTab([
    _infoRow('Appearance', p.appearance),
    _infoRow('Face', p.faceDetails),
    _infoRow('Hair', p.hairstyle),
    _infoRow('Clothing', p.clothing),
    if (p.costumeVariations.isNotEmpty)
      _infoRow('Costume variations', p.costumeVariations),
    if (p.expressionReferences.isNotEmpty)
      _infoRow('Expressions', p.expressionReferences),
  ]);

  Widget _tabVoice(CharacterProfile p) => _infoTab([
    _infoRow('Voice', p.voiceDescription),
    if (p.dialogueStyle.isNotEmpty)
      _infoRow('Dialogue style', p.dialogueStyle),
  ]);

  Widget _tabStory(CharacterProfile p) => _infoTab([
    _infoRow('Background', p.background),
    if (p.motivations.isNotEmpty) _infoRow('Motivations', p.motivations),
    if (p.goals.isNotEmpty) _infoRow('Goals', p.goals),
    if (p.characterArc.isNotEmpty) _infoRow('Character arc', p.characterArc),
    if (p.relationships.isNotEmpty) _infoRow('Relationships', p.relationships),
    if (p.continuityNotes.isNotEmpty)
      _infoRow('Continuity', p.continuityNotes),
  ]);

  Widget _tabScenes(CharacterProfile p) => _infoTab([
    const Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Text(
        'Scenes this character appears in are managed in Scene Director.',
        style: TextStyle(color: _muted, fontSize: 12),
      ),
    ),
    if (p.tag == 'Sample')
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _divider),
        ),
        child: const Text(
          'Sample character — add to scenes via Scene Director.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ),
  ]);

  Widget _tabSheet(CharacterProfile p) => SingleChildScrollView(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CHARACTER SHEET',
          style: TextStyle(
            color: _gold,
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _divider),
          ),
          child: Text(
            p.characterSheet,
            style: const TextStyle(fontSize: 12, height: 1.6),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .04),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: const Text(
            'Image to 3D model: not available yet (blocked)',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _tabBlender(CharacterProfile p) => SingleChildScrollView(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '3D / BLENDER',
          style: TextStyle(
            color: _gold,
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        // Model info
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.view_in_ar_outlined, size: 14, color: _muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      p.modelAsset.isNotEmpty
                          ? p.modelAsset.split('/').last
                          : 'No 3D model assigned',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.modelAsset.isNotEmpty ? Colors.white : _muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (p.modelAsset.isNotEmpty) ...[
                const SizedBox(height: 4),
                const Text(
                  'Placeholder geometry — replace with a real export from Blender.',
                  style: TextStyle(fontSize: 11, color: _muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Blender status
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _divider),
          ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _blenderLoading
                            ? Icons.hourglass_empty
                            : (_blenderAvailable
                                ? Icons.check_circle
                                : Icons.block),
                        size: 16,
                        color: _blenderLoading
                            ? _muted
                            : (_blenderAvailable
                                ? const Color(0xFF4CAF50)
                                : _muted),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _blenderLoading
                              ? 'Checking Blender...'
                              : (_blenderAvailable
                                  ? 'Blender available'
                                  : 'Blender unavailable'),
                          style: TextStyle(
                            fontSize: 12,
                            color: _blenderLoading ? _muted : Colors.white,
                            fontWeight: _blenderAvailable
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _blenderMessage,
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                  if (_blenderVersion != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _blenderVersion!,
                      style: TextStyle(fontSize: 10, color: _muted),
                    ),
                  ],
                  if (_blenderPath != null) ...[
                    const SizedBox(height: 4),
                    SelectableText(
                      _blenderPath!,
                      style: TextStyle(fontSize: 9, color: _muted),
                      maxLines: 1,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Tooltip(
                    message: _blenderAvailable
                        ? 'Launch Blender from this system'
                        : 'Install Blender from blender.org to enable 3D character editing',
                    child: FilledButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 13),
                      label: const Text('Launch Blender',
                          style: TextStyle(fontSize: 12)),
                      onPressed: _blenderLoading ||
                              _blenderLaunchWorking ||
                              !_blenderAvailable
                          ? null
                          : _launchBlender,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF22222C),
                        foregroundColor: _blenderAvailable
                            ? Colors.white
                            : _muted,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ),
        ),
        const SizedBox(height: 12),
        // Blocked features
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .04),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: const Text(
            'Blocked (requires Blender): rig export, pose library, '
            'animation bake, procedural shaders, physics simulation.',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontStyle: FontStyle.italic,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _infoTab(List<Widget> rows) => ListView(
    padding: const EdgeInsets.all(14),
    children: rows,
  );

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: _gold,
            fontSize: 9,
            letterSpacing: 1.2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.isNotEmpty ? value : '—',
          style: const TextStyle(fontSize: 12, height: 1.5),
        ),
      ],
    ),
  );

  // ── Narrow detail view ────────────────────────────────────────────────────

  Widget _buildNarrowDetail(CharacterProfile profile) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Detail top bar
      Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _divider)),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () =>
                  setState(() => _narrowDetailOpen = false),
            ),
            Expanded(
              child: Text(
                profile.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => _openEditor(profile),
              style: TextButton.styleFrom(foregroundColor: _gold),
              child: const Text('Edit profile'),
            ),
          ],
        ),
      ),
      // Avatar
      SizedBox(
        height: 160,
        child: Stack(
          alignment: Alignment.center,
          children: [
            profile.tag == 'Sample'
                ? characterAvatar(profile, size: 120)
                : _largePhotoAvatar(profile.referencePhotoPath),
          ],
        ),
      ),
      // Tabs
      _inspectorTabs(),
      Expanded(
        child: TabBarView(
          controller: _tabController,
          children: [
            _tabProfile(profile),
            _tabLook(profile),
            _tabVoice(profile),
            _tabStory(profile),
            _tabScenes(profile),
            _tabSheet(profile),
            _tabBlender(profile),
          ],
        ),
      ),
    ],
  );

  // ── Editor form ────────────────────────────────────────────────────────────

  Widget _buildEditor() => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildEditorFields(),
            ),
          ),
        ),
        _buildSaveFooter(),
      ],
    ),
  );

  List<Widget> _buildEditorFields() => [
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
          if (_editing == null) ...[
            _section('PRESET', Icons.start_outlined),
            Row(
              children: [
                Expanded(
                  child: DropdownButton<CharacterProfile>(
                    hint: const Text('Start from a character preset'),
                    isExpanded: true,
                    items: kCharacterPresets.map((preset) {
                      return DropdownMenuItem<CharacterProfile>(
                        value: preset,
                        child: Text(
                          preset.name,
                        ),
                      );
                    }).toList(),
                    onChanged: (preset) {
                      if (preset != null) _applyPreset(preset);
                    },
                  ),
                ),
              ],
            ),
            const Text(
              'A preset fills the form so you can edit it into your own character.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'Design the character.',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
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
          const SizedBox(height: 16),
        ];

  Widget _buildSaveFooter() => Container(
    padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: _divider)),
    ),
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
      style: FilledButton.styleFrom(
        backgroundColor: _gold,
        foregroundColor: Colors.black87,
        minimumSize: const Size.fromHeight(44),
      ),
    ),
  );

  // ── Form helpers ───────────────────────────────────────────────────────────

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
      items: const [
        'Feminine',
        'Masculine',
        'Androgynous',
        'Non-binary',
        'Unspecified',
      ]
          .map(
            (value) =>
                DropdownMenuItem(value: value, child: Text(value)),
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
            label: const Text(
              'Add reference photo (JPG, PNG, WEBP · max 10 MB)',
            ),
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
          color: isPending
              ? _gold.withValues(alpha: .4)
              : const Color(0xFF2A2A34),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.image_outlined,
            size: 14,
            color: isPending ? _gold : _muted,
          ),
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
    margin: const EdgeInsets.only(top: 8),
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
        margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _gold.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _gold.withValues(alpha: .3)),
        ),
        child: Text(message, style: const TextStyle(color: _gold, fontSize: 12)),
      ),
    ],
  );
}
