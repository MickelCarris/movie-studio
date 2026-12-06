/// Movie Brain on every screen.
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
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(14),
              ),
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(14),
                ),
                onTap: () => openMovieBrainPanel(brain),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        color: Color(0xFF101014),
                        size: 22,
                      ),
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
        pageBuilder: (dialogContext, _, _) => Align(
          alignment: Alignment.centerRight,
          child: LayoutBuilder(
            builder: (layoutContext, constraints) {
              final width = constraints.maxWidth < 430
                  ? constraints.maxWidth
                  : 430.0;
              return SizedBox(
                width: width,
                height: constraints.maxHeight,
                child: Material(
                  color: const Color(0xFF18181F),
                  elevation: 12,
                  child: SafeArea(
                    left: false,
                    right: true,
                    child: MovieBrainPanelBody(hub: hub),
                  ),
                ),
              );
            },
          ),
        ),
        transitionBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => AnimatedPadding(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 240,
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
            ),
            child: Material(
              color: const Color(0xFF18181F),
              child: SafeArea(top: false, child: MovieBrainPanelBody(hub: hub)),
            ),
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
        return Material(
          color: const Color(0xFF18181F),
          elevation: 0,
          child: Column(
            children: [
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFF2A2A34))),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.psychology_outlined,
                        color: colors.primary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MOVIE BRAIN',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                          ),
                          Text(
                            'Workspace: ${hub.activeWorkspace}',
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close Movie Brain',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, contentConstraints) {
                    return ListView(
                      primary: false,
                      padding: const EdgeInsets.all(12),
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final prompt in const [
                              'Analyze this scene',
                              'Improve pacing',
                              'Prepare a shot list',
                              'Review dialogue',
                              'Prepare export',
                            ])
                              ActionChip(
                                label: Text(
                                  prompt,
                                  style: const TextStyle(fontSize: 10),
                                ),
                                onPressed: hub.busy || plan != null
                                    ? null
                                    : () {
                                        _input.text = prompt;
                                        _execute();
                                      },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: contentConstraints.maxWidth,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF101014),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF2A2A34)),
                          ),
                          child: LayoutBuilder(
                            builder: (context, providerConstraints) {
                              final dropdown = Material(
                                type: MaterialType.transparency,
                                child: DropdownButton<BrainProvider>(
                                  key: const Key('globalBrainProvider'),
                                  value: hub.provider,
                                  isDense: true,
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  items: [
                                    for (final p in BrainProvider.values)
                                      DropdownMenuItem(
                                        value: p,
                                        child: Text(
                                          p.label,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: hub.busy
                                      ? null
                                      : (value) {
                                          if (value == null) return;
                                          hub.update(
                                            () => hub.provider = value,
                                          );
                                          hub.host?.refreshStatus();
                                        },
                                ),
                              );
                              final statusText =
                                  status != null && status.message.isNotEmpty
                                  ? Text(
                                      status.message,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: const TextStyle(
                                        fontSize: 9,
                                        color: Colors.white54,
                                      ),
                                    )
                                  : null;
                              if (providerConstraints.maxWidth < 300) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Provider',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.white54,
                                      ),
                                    ),
                                    SizedBox(
                                      width: double.infinity,
                                      child: dropdown,
                                    ),
                                    ?statusText,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  const Text(
                                    'Provider',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.white54,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(flex: 3, child: dropdown),
                                  if (statusText != null) ...[
                                    const SizedBox(width: 8),
                                    Expanded(flex: 2, child: statusText),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('globalBrainInput'),
                          controller: _input,
                          minLines: 2,
                          maxLines: 5,
                          style: const TextStyle(fontSize: 14, color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Tell Movie Brain what to do…',
                            hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                            isDense: false,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.06),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: Color(0xFFCFB25A), width: 1.5),
                            ),
                          ),
                          onSubmitted: (_) => _execute(),
                        ),
                        const SizedBox(height: 8),
                        // Quick action chips
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final entry in const [
                              ('✨ Make it stunning', 'Make it stunning'),
                              ('🎵 Add music',        'Add music'),
                              ('💬 Add subtitles',    'Add subtitles'),
                              ('🎬 Export movie',     'Export movie'),
                              ('🌅 Add fade',         'Add fade'),
                              ('↩ Undo',             'Undo'),
                            ])
                              ActionChip(
                                label: Text(entry.$1, style: const TextStyle(fontSize: 11)),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                visualDensity: VisualDensity.compact,
                                onPressed: (hub.busy || plan != null)
                                    ? null
                                    : () {
                                        _input.text = entry.$2;
                                        _execute();
                                      },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              key: const Key('globalBrainExecute'),
                              onPressed: hub.busy || plan != null
                                  ? null
                                  : _execute,
                              icon: hub.busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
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
                              const SizedBox(width: 6),
                              FilledButton.icon(
                                key: const Key('globalBrainConfirm'),
                                onPressed: () => hub.host?.confirm(),
                                icon: const Icon(Icons.check, size: 15),
                                label: const Text('Confirm',
                                    style: TextStyle(fontWeight: FontWeight.w600)),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.green.shade700,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                ),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton.icon(
                                key: const Key('globalBrainCancel'),
                                onPressed: () => hub.host?.cancel(),
                                icon: const Icon(Icons.close, size: 15),
                                label: const Text('Cancel'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.redAccent,
                                  side: const BorderSide(
                                      color: Colors.redAccent, width: 1),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (plan != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: Colors.blueAccent.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '📋  ${plan.summary}',
                                  style: const TextStyle(fontSize: 12,
                                      color: Colors.white.withValues(alpha: 0.8),
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 6),
                                ...plan.steps.asMap().entries.map((e) => Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${e.key + 1}. ',
                                          style: const TextStyle(fontSize: 11,
                                              color: Colors.white38,
                                              fontWeight: FontWeight.bold)),
                                      Expanded(
                                        child: Text(e.value.description,
                                            style: const TextStyle(
                                                fontSize: 11, color: Colors.white60)),
                                      ),
                                    ],
                                  ),
                                )),
                              ],
                            ),
                          ),
                        ],
                        if (hub.isThinking)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: Text(
                              'Reading your request. The local AI can take up to a minute.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white60,
                              ),
                            ),
                          ),
                        if (hub.notice != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              hub.notice!,
                              style: TextStyle(
                                color: Colors.orange.shade300,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        if (hub.status.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              hub.status,
                              key: const Key('globalBrainStatus'),
                              style: TextStyle(
                                color: hub.statusIsError
                                    ? colors.error
                                    : Colors.green.shade300,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
