// Watch the planned film before making it: every shot, moving, without voices.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../golden/bgs.dart';
import '../golden/film_maker.dart' show loadPlaces;
import '../golden/planner.dart';
import '../golden/episode.dart' show Timeline;
import '../golden/scenes.dart';

/// What the user wants for a line whose picture is wrong.
class WatchAnswer {
  final String line;
  final bool redo; // true: have it acted again; false: edit the script
  const WatchAnswer(this.line, {required this.redo});
}

/// A mouth that moves while there is no voice yet.
List<double> silentMouth(double d) => [
      for (var i = 0; i < (d * fps).floor(); i++) math.max(0.0, 0.12 + 0.5 * math.sin(i / fps * 17).abs() * (0.6 + 0.4 * math.sin(i / fps * 5.3)))
    ];

/// The shots with the time they will roughly take.
Timeline roughTimeline(PlanResult plan) {
  var t = 0.0;
  final out = <Planned>[];
  for (final s in plan.episode.shots) {
    final speech = s.talks ? s.line!.split(' ').length * 0.42 : 0.0;
    final d = s.talks ? 0.65 + speech + ((s.ex['tail'] as num?) ?? 0) : s.dur!;
    out.add(Planned(s, t, d.toDouble(), s.talks ? 0.25 : 0, s.talks ? silentMouth(speech) : null));
    t += d;
  }
  return Timeline(out, t);
}

class WatchPage extends StatefulWidget {
  final PlanResult plan;
  const WatchPage({super.key, required this.plan});
  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> with SingleTickerProviderStateMixin {
  late final Timeline _tl = roughTimeline(widget.plan);
  final _places = Places();
  PlaceImages? _pl;
  late final Ticker _ticker = createTicker(_tick);
  final _t = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  bool _playing = false;
  int _shot = 0, _loading = -1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open(0, play: true);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    _pl?.reel.dispose();
    _places.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (!_playing || _pl == null || _loading >= 0) return;
    final s = _tl.shots[_shot], t = _t.value + math.min(dt, 0.1);
    if (t < s.t0 + s.d) {
      _t.value = t;
    } else if (_shot + 1 < _tl.shots.length) {
      _open(_shot + 1, play: true);
    } else {
      _play(false);
    }
  }

  void _play(bool on) {
    if (on && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    if (!on && _ticker.isActive) _ticker.stop();
    if (mounted) setState(() => _playing = on);
  }

  /// Goes to shot [i]; its place is painted first if it is new.
  Future<void> _open(int i, {required bool play}) async {
    setState(() => _loading = i);
    try {
      final pl = await loadPlaces(_places, [_tl.shots[i].shot]);
      await pl.reel.ready(_tl.shots[i].shot);
      if (!mounted || _loading != i) return pl.reel.dispose();
      final before = _pl;
      WidgetsBinding.instance.addPostFrameCallback((_) => before?.reel.dispose()); // the shot before

      setState(() {
        _pl = pl;
        _shot = i;
        _loading = -1;
        _error = null;
      });
      _t.value = _tl.shots[i].t0;
      _play(play);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = -1;
          _error = 'This shot could not be drawn: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _tl.shots[_shot], line = widget.plan.lines[s.id], theme = Theme.of(context);
    final plain = s.ex['generic'] == 1;
    return Scaffold(
      appBar: AppBar(title: Text('Watch first · ${_shot + 1} of ${_tl.shots.length}')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: Colors.black,
                child: _pl == null
                    ? const Center(child: CircularProgressIndicator())
                    : GestureDetector(
                        onTap: () => _play(!_playing),
                        child: RepaintBoundary(child: CustomPaint(painter: _FilmPainter(s, _t, _pl!, widget.plan))),
                      ),
              ),
            ),
          ),
          Slider(
            value: _shot.toDouble(),
            max: math.max(1, _tl.shots.length - 1).toDouble(),
            divisions: math.max(1, _tl.shots.length - 1),
            onChanged: _tl.shots.length < 2 ? null : (v) => _open(v.round(), play: false),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: 'Back', iconSize: 36, onPressed: _shot == 0 ? null : () => _open(_shot - 1, play: _playing), icon: const Icon(Icons.skip_previous)),
            IconButton.filled(
                tooltip: _playing ? 'Pause' : 'Play', iconSize: 40, onPressed: () => _play(!_playing), icon: Icon(_playing ? Icons.pause : Icons.play_arrow)),
            IconButton(tooltip: 'Again', iconSize: 32, onPressed: () => _open(_shot, play: true), icon: const Icon(Icons.replay)),
            IconButton(
                tooltip: 'Next',
                iconSize: 36,
                onPressed: _shot + 1 >= _tl.shots.length ? null : () => _open(_shot + 1, play: _playing),
                icon: const Icon(Icons.skip_next)),
          ]),
          const SizedBox(height: 8),
          Text(s.shot.talks ? '${s.shot.speaker}: ${s.shot.line}' : '[${line ?? describeShot(s.shot)}]', style: theme.textTheme.titleMedium),
          if (_error != null) Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          if (plain)
            Card(
              color: Colors.amber.shade100,
              child: const Padding(padding: EdgeInsets.all(10), child: Text('The app can not act this line yet: people only stand there.')),
            ),
          if (line != null) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              FilledButton.tonalIcon(
                onPressed: namesIn(line, widget.plan.episode.cast).isEmpty ? null : () => Navigator.pop(context, WatchAnswer(line, redo: true)),
                icon: const Icon(Icons.theater_comedy),
                label: const Text('Act this differently'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, WatchAnswer(line, redo: false)),
                icon: const Icon(Icons.edit),
                label: const Text('Change the line'),
              ),
            ]),
          ],
          const SizedBox(height: 12),
          const Text('No voices yet: this only shows the pictures. The film itself is smoother and has voices, music and sounds.'),
        ]),
      ),
    );
  }
}

class _FilmPainter extends CustomPainter {
  final Planned s;
  final ValueNotifier<double> t;
  final PlaceImages pl;
  final PlanResult plan;
  _FilmPainter(this.s, this.t, this.pl, this.plan) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 1280, size.height / 720);
    paintScene(canvas, s, (t.value - s.t0).clamp(0.0, s.d - 0.001), pl, plan.episode.cast);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FilmPainter old) => old.s != s || old.pl != pl;
}
