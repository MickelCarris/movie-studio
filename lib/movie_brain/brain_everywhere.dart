/// Movie Brain on every screen: a small tab on the right edge opens a side
/// panel (PC, wide windows) or a bottom sheet (phone). The plan / Confirm /
/// Cancel flow is the same one the Movie Editor uses (see brain_hub.dart).
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'brain_ai_client.dart';
import 'brain_hub.dart';

const double wideLayoutWidth = 760;

class MovieBrainEverywhere extends StatelessWidget {
  const MovieBrainEverywhere({super.key, required this.child, this.hub});

  final Widget child;
  final MovieBrainHub? hub;

  @override
  Widget build(BuildContext context) {
    final brain = hub ?? MovieBrainHub.instance;
    return Stack(
      children: [
        child,
        Positioned(
          right: 0,
          top: MediaQuery.sizeOf(context).height * 0.42,
          child: SafeArea(
            child: Material(
              key: const Key('movieBrainEverywhereButton'),
              color: Theme.of(context).colorScheme.primary,
              elevation: 6,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                onTap: () => openMovieBrainPanel(brain),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, color: Color(0xFF101014), size: 22),
                      SizedBox(height: 4),
                      RotatedBox(
                        quarterTurns: 3,
                        child: Text(
                          'MOVIE BRAIN',
                          style: TextStyle(
                            color: Color(0xFF101014),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Open the global panel above whatever screen is showing.
Future<void> openMovieBrainPanel(MovieBrainHub hub) async {
  final context = hub.navigatorKey.currentContext;
  if (context == null || hub.panelOpen) return;
  hub.panelOpen = true;
  try {
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    if (wide) {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close Movie Brain',
        barrierColor: Colors.black38,
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, _, _) => Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 430,
            height: double.infinity,
            child: Material(
              elevation: 12,
              child: SafeArea(child: MovieBrainPanelBody(hub: hub)),
            ),
          ),
        ),
        transitionBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(animation),
          child: child,
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.75,
            child: MovieBrainPanelBody(hub: hub),
          ),
        ),
      );
    }
  } finally {
    hub.panelOpen = false;
  }
}

class MovieBrainPanelBody extends StatefulWidget {
  const MovieBrainPanelBody({super.key, required this.hub});

  final MovieBrainHub hub;

  @override
  State<MovieBrainPanelBody> createState() => _MovieBrainPanelBodyState();
}

class _MovieBrainPanelBodyState extends State<MovieBrainPanelBody> {
  final TextEditingController _input = TextEditingController();

  MovieBrainHub get hub => widget.hub;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _execute() async {
    final text = _input.text.trim();
    if (text.isEmpty) {
      hub.update(() {
        hub.status = 'Please type an instruction.';
        hub.statusIsError = true;
      });
      return;
    }
    if (hub.host == null) {
      // Open the editor underneath, then come back to this panel.
      Navigator.of(context).pop();
      final error = await hub.send(text);
      if (error != null) {
        hub.update(() {
          hub.status = error;
          hub.statusIsError = true;
        });
      }
      await openMovieBrainPanel(hub);
      return;
    }
    _input.clear();
    final error = await hub.send(text);
    if (error != null) {
      hub.update(() {
        hub.status = error;
        hub.statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final plan = hub.pendingPlan;
        final status = hub.aiStatus;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'MOVIE BRAIN',
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Text(
              'Ask from any screen. Editing requests open the Movie Editor; you '
              'approve every change before it happens.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('AI: '),
                DropdownButton<BrainProvider>(
                  key: const Key('globalBrainProvider'),
                  value: hub.provider,
                  items: [
                    for (final p in BrainProvider.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: hub.busy
                      ? null
                      : (value) {
                          if (value == null) return;
                          hub.update(() => hub.provider = value);
                          hub.host?.refreshStatus();
                        },
                ),
              ],
            ),
            if (status != null && status.message.isNotEmpty)
              Text(status.message, style: const TextStyle(fontSize: 11, color: Colors.white60)),
            const SizedBox(height: 8),
            TextField(
              key: const Key('globalBrainInput'),
              controller: _input,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'e.g. "Add the piano music quietly and fade out at the end"',
                isDense: true,
              ),
              onSubmitted: (_) => _execute(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('globalBrainExecute'),
                  onPressed: hub.busy || plan != null ? null : _execute,
                  icon: hub.busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow),
                  label: Text(
                    hub.isThinking
                        ? 'Thinking...'
                        : hub.isExecuting
                            ? 'Executing...'
                            : 'Execute',
                  ),
                ),
                if (plan != null) ...[
                  FilledButton.tonal(
                    key: const Key('globalBrainConfirm'),
                    onPressed: () => hub.host?.confirm(),
                    child: const Text('Confirm'),
                  ),
                  TextButton(
                    key: const Key('globalBrainCancel'),
                    onPressed: () => hub.host?.cancel(),
                    child: const Text('Cancel'),
                  ),
                ],
              ],
            ),
            if (plan != null) ...[
              const SizedBox(height: 12),
              Text('Plan: ${plan.summary}', style: const TextStyle(fontSize: 12)),
              for (final step in plan.steps)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '• ${step.description}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
            ],
            if (hub.isThinking)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Reading your request. The local AI can take up to a minute.',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ),
            if (hub.notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(hub.notice!, style: TextStyle(color: Colors.orange.shade300, fontSize: 12)),
              ),
            if (hub.status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  hub.status,
                  key: const Key('globalBrainStatus'),
                  style: TextStyle(
                    color: hub.statusIsError ? colors.error : Colors.green.shade300,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
