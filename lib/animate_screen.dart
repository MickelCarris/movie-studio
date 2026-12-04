/// Cutout 2D animation screen: pick/describe a scene, preview it, render
/// to MP4, and drop the result into the Movie Editor timeline.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

// â”€â”€ Design tokens (same palette as the rest of the studio) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
const _kBg = Color(0xFF101014);
const _kPanel = Color(0xFF1B1B22);
const _kBorder = Color(0xFF2A2A34);
const _kMuted = Color(0xFF96949E);
const _kGold = Color(0xFFD6AD62);
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFCF6679);

// â”€â”€ Built-in character cards â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String name;
  final String emoji;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 90,
        decoration: BoxDecoration(
          color: selected ? color.withAlpha(40) : _kPanel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 4),
            Text(
              name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected ? color : _kMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// â”€â”€ Main screen â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

/// The Animate screen. Set [initialSceneDescription], [initialCharacterIds],
/// [initialBackground] and [initialDurationSeconds] when arriving from Movie
/// Brain's make_scene action.
class AnimateScreen extends StatefulWidget {
  const AnimateScreen({
    super.key,
    this.initialSceneDescription = '',
    this.initialCharacterIds = const ['kittu'],
    this.initialBackground = 'sky',
    this.initialDurationSeconds = 6.0,
    this.onAddToTimeline,
  });

  final String initialSceneDescription;
  final List<String> initialCharacterIds;
  final String initialBackground;
  final double initialDurationSeconds;

  /// Called with the backend media asset URL when the user taps "Add to timeline".
  final void Function(String resultUrl)? onAddToTimeline;

  @override
  State<AnimateScreen> createState() => _AnimateScreenState();
}

class _AnimateScreenState extends State<AnimateScreen> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _durCtrl;

  final Set<String> _selectedChars = {};
  String _background = 'sky';
  String _mode = 'preview';

  String _jobStatus = '';   // queued / processing / completed / failed
  int _progressFrames = 0;
  int _totalFrames = 0;
  String? _resultUrl;
  double? _secondsPerSecond;
  String? _error;

  Timer? _pollTimer;
  bool _polling = false;
  final http.Client _client = http.Client();

  static const _builtinChars = [
    {'id': 'kittu', 'name': 'Kittu', 'emoji': 'ðŸ±', 'color': Color(0xFFFF7832)},
    {'id': 'meena', 'name': 'Meena', 'emoji': 'ðŸŽ“', 'color': Color(0xFFAA55CC)},
    {'id': 'vada',  'name': 'Vada',  'emoji': 'ðŸŒ­', 'color': Color(0xFF4CAF50)},
  ];

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.initialSceneDescription);
    _durCtrl = TextEditingController(
      text: widget.initialDurationSeconds.toStringAsFixed(0),
    );
    _selectedChars.addAll(widget.initialCharacterIds);
    _background = widget.initialBackground;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _descCtrl.dispose();
    _durCtrl.dispose();
    _client.close();
    super.dispose();
  }

  // â”€â”€ Build the scene spec JSON â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Map<String, dynamic> _buildSpec() {
    final dur = double.tryParse(_durCtrl.text.trim()) ?? 6.0;
    final clampedDur = dur.clamp(1.0, 60.0);
    final chars = _selectedChars.isEmpty ? ['kittu'] : _selectedChars.toList();

    // Distribute characters across the scene
    final positions = <List<double>>[];
    final n = chars.length;
    for (var i = 0; i < n; i++) {
      positions.add([0.2 + 0.6 * i / (n > 1 ? n - 1 : 1), 0.62]);
    }

    final charDefs = <Map<String, dynamic>>[];
    final timeline = <String, List<Map<String, dynamic>>>{};

    for (var i = 0; i < chars.length; i++) {
      final cid = chars[i];
      final pos = positions[i];
      charDefs.add({
        'id': cid,
        'position': pos,
        'scale': 1.0,
        'facing': pos[0] > 0.5 ? 'left' : 'right',
      });
      // Simple default timeline: idle first third, talk middle, wave last third
      final t1 = clampedDur / 3;
      final t2 = clampedDur * 2 / 3;
      timeline[cid] = [
        {'action': 'idle', 'start': 0, 'end': t1},
        {'action': 'talk', 'start': t1, 'end': t2},
        {'action': 'wave', 'start': t2, 'end': clampedDur},
      ];
    }

    return {
      'duration': clampedDur,
      'fps': 12,
      'background': {'type': _background},
      'characters': charDefs,
      'timeline': timeline,
      'camera': {'type': 'static'},
    };
  }

  // â”€â”€ API calls â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Future<void> _startRender() async {
    setState(() {
      _jobStatus = 'starting';
      _resultUrl = null;
      _error = null;
      _progressFrames = 0;
      _totalFrames = 0;
      _secondsPerSecond = null;
    });

    final spec = _buildSpec();
    try {
      final response = await _client
          .post(
            ApiConfig.animationRenderUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'spec': spec, 'mode': _mode}),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 202) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final jid = body['job_id'] as String;
        setState(() {
          _jobStatus = 'queued';
        });
        _startPolling(jid);
      } else {
        final body = jsonDecode(response.body);
        setState(() {
          _error = body is Map ? (body['detail'] ?? 'Server error').toString() : 'Server error';
          _jobStatus = 'failed';
        });
      }
    } on TimeoutException {
      setState(() {
        _error = 'The backend took too long to respond.';
        _jobStatus = 'failed';
      });
    } on Exception catch (e) {
      setState(() {
        _error = 'Could not reach the backend: $e';
        _jobStatus = 'failed';
      });
    }
  }

  void _startPolling(String jobId) {
    _pollTimer?.cancel();
    _polling = true;
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!_polling || !mounted) return;
      try {
        final r = await _client
            .get(ApiConfig.animationStatusUri(jobId))
            .timeout(const Duration(seconds: 8));
        if (!mounted) return;
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        final status = body['status'] as String? ?? '';
        setState(() {
          _jobStatus = status;
          _progressFrames = (body['progress_frames'] as num?)?.toInt() ?? 0;
          _totalFrames = (body['total_frames'] as num?)?.toInt() ?? 0;
          _secondsPerSecond = (body['seconds_per_second'] as num?)?.toDouble();
          if (status == 'completed') {
            _resultUrl = ApiConfig.animationResultUri(jobId).toString();
          }
          if (status == 'failed') {
            _error = body['error']?.toString() ?? 'Render failed.';
          }
        });
        if (status == 'completed' || status == 'failed') {
          _polling = false;
          _pollTimer?.cancel();
        }
      } on Exception {
        // Network blip â€” keep polling
      }
    });
  }

  // â”€â”€ UI â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        return Scaffold(
          backgroundColor: _kBg,
          appBar: AppBar(
            backgroundColor: _kPanel,
            foregroundColor: Colors.white,
            title: const Text('Animate', style: TextStyle(fontWeight: FontWeight.bold)),
            elevation: 0,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: _kBorder),
            ),
          ),
          body: isWide
              ? Row(
                  children: [
                    SizedBox(
                      width: 300,
                      child: SingleChildScrollView(child: _buildControls(context)),
                    ),
                    const VerticalDivider(width: 1, color: _kBorder),
                    Expanded(child: _buildPreviewPanel(context)),
                  ],
                )
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      _buildControls(context),
                      const Divider(color: _kBorder),
                      _buildPreviewPanel(context),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildControls(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        // Scene description
        const Text(
          'Scene description',
          style: TextStyle(color: _kMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Kittu and Meena laugh together in the parkâ€¦',
            hintStyle: const TextStyle(color: _kMuted),
            filled: true,
            fillColor: _kPanel,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _kBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _kBorder),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        const SizedBox(height: 16),

        // Characters
        const Text(
          'Characters',
          style: TextStyle(color: _kMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final ch in _builtinChars)
              Padding(
                padding: EdgeInsets.zero,
                child: _CharacterCard(
                  id: ch['id'] as String,
                  name: ch['name'] as String,
                  emoji: ch['emoji'] as String,
                  color: ch['color'] as Color,
                  selected: _selectedChars.contains(ch['id'] as String),
                  onTap: () => setState(() {
                    final id = ch['id'] as String;
                    if (_selectedChars.contains(id)) {
                      if (_selectedChars.length > 1) _selectedChars.remove(id);
                    } else {
                      _selectedChars.add(id);
                    }
                  }),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Background
        const Text(
          'Background',
          style: TextStyle(color: _kMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'sky', label: Text('Sky'), icon: Icon(Icons.wb_sunny, size: 14)),
            ButtonSegment(value: 'room', label: Text('Room'), icon: Icon(Icons.home, size: 14)),
            ButtonSegment(value: 'street', label: Text('Street'), icon: Icon(Icons.location_city, size: 14)),
          ],
          selected: {_background},
          onSelectionChanged: (s) => setState(() => _background = s.first),
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? _kGold.withAlpha(50) : _kPanel,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? _kGold : _kMuted,
            ),
            side: WidgetStateProperty.all(const BorderSide(color: _kBorder)),
          ),
        ),
        const SizedBox(height: 16),

        // Duration
        const Text(
          'Duration (seconds)',
          style: TextStyle(color: _kMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 100,
          child: TextField(
            controller: _durCtrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: '6',
              hintStyle: const TextStyle(color: _kMuted),
              filled: true,
              fillColor: _kPanel,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Mode
        const Text(
          'Quality',
          style: TextStyle(color: _kMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'preview', label: Text('Preview\n320pxÂ·8fps'), icon: Icon(Icons.preview, size: 14)),
            ButtonSegment(value: 'final', label: Text('Final\n720pÂ·12fps'), icon: Icon(Icons.hd, size: 14)),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? _kGold.withAlpha(50) : _kPanel,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected) ? _kGold : _kMuted,
            ),
            side: WidgetStateProperty.all(const BorderSide(color: _kBorder)),
          ),
        ),
        const SizedBox(height: 20),

        // Render button
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _isRendering ? null : _startRender,
            icon: _isRendering
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.movie_creation, size: 16),
            label: Text(_isRendering ? 'Renderingâ€¦' : 'Render Animation'),
            style: FilledButton.styleFrom(
              backgroundColor: _kGold,
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
        ],
      ),
    );
  }

  bool get _isRendering =>
      _jobStatus == 'queued' || _jobStatus == 'processing' || _jobStatus == 'starting';

  Widget _buildPreviewPanel(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Result',
            style: TextStyle(
              color: _kGold,
              fontSize: 15,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),

          // Status card
          if (_jobStatus.isNotEmpty) ...[
            _buildStatusCard(),
            const SizedBox(height: 12),
          ],

          // Result video placeholder
          if (_resultUrl != null) ...[
            _buildResultCard(),
          ] else ...[
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: _kPanel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kBorder),
              ),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.movie_creation_outlined, color: _kMuted, size: 40),
                    SizedBox(height: 8),
                    Text(
                      'Pick characters, set a background,\nthen tap Render.',
                      style: TextStyle(color: _kMuted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Character bio cards
          const Text(
            'Characters in this studio',
            style: TextStyle(
              color: _kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          _buildCharacterBios(),
        ],
      ),
    );
  }

  Widget _buildStatusCard() {
    final done = _jobStatus == 'completed';
    final failed = _jobStatus == 'failed';
    final progress = _totalFrames > 0 ? _progressFrames / _totalFrames : 0.0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: done ? _kGreen : failed ? _kRed : _kBorder,
          width: done || failed ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                done
                    ? Icons.check_circle
                    : failed
                        ? Icons.error
                        : Icons.sync,
                color: done ? _kGreen : failed ? _kRed : _kGold,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                done
                    ? 'Done!'
                    : failed
                        ? 'Failed'
                        : _jobStatus == 'processing'
                            ? 'Rendering framesâ€¦'
                            : 'Queuedâ€¦',
                style: TextStyle(
                  color: done ? _kGreen : failed ? _kRed : Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              if (_secondsPerSecond != null)
                Text(
                  '${_secondsPerSecond!.toStringAsFixed(1)}s/s',
                  style: const TextStyle(color: _kMuted, fontSize: 11),
                ),
            ],
          ),
          if (!done && !failed && _totalFrames > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: _kBorder,
              valueColor: const AlwaysStoppedAnimation(_kGold),
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
            ),
            const SizedBox(height: 4),
            Text(
              '$_progressFrames / $_totalFrames frames',
              style: const TextStyle(color: _kMuted, fontSize: 11),
            ),
          ],
          if (failed && _error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: const TextStyle(color: _kRed, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kGreen, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.movie, color: _kGreen, size: 16),
              const SizedBox(width: 8),
              const Text(
                'Animation ready',
                style: TextStyle(color: _kGreen, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              if (_secondsPerSecond != null)
                Text(
                  '${_secondsPerSecond!.toStringAsFixed(1)}s/s',
                  style: const TextStyle(color: _kMuted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  // Open in browser for preview
                  final url = _resultUrl!;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Result: $url'),
                      action: SnackBarAction(label: 'OK', onPressed: () {}),
                    ),
                  );
                },
                icon: const Icon(Icons.open_in_new, size: 14),
                label: const Text('View URL'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kGold,
                  side: const BorderSide(color: _kBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
              if (widget.onAddToTimeline != null)
                FilledButton.icon(
                  onPressed: () => widget.onAddToTimeline!(_resultUrl!),
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Add to timeline'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kGold,
                    foregroundColor: Colors.black87,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCharacterBios() {
    final bios = {
      'kittu': 'Cheeky cat-kid. Loves mischief and is surprisingly brave. '
          'Orange outfit, cat ears, lively tail.',
      'meena': 'Sharp, funny girl. Quick wit, big glasses, never misses a beat. '
          'Purple outfit, long hair.',
      'vada': 'Round, greedy, lovable sidekick. Always thinking about snacks. '
          'Green outfit, golden skin.',
    };

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final ch in _builtinChars)
          Container(
            width: 160,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _kPanel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      ch['emoji'] as String,
                      style: const TextStyle(fontSize: 18),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        ch['name'] as String,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  bios[ch['id'] as String] ?? '',
                  style: const TextStyle(color: _kMuted, fontSize: 11),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
