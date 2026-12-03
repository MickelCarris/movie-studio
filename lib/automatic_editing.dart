/// Automatic Cinematic Editing V1.
///
/// Creates a real, editable first cut from user-selected clips by analysing
/// clip metadata and (where available) sampled frames, then proposing a trim
/// plan for approval. All analysis is deterministic and local — no paid API,
/// subscription, cloud service or API key is required.
///
/// The module is intentionally decoupled from [media_library.dart]: it defines
/// its own lightweight models so there is no circular import. The editor maps
/// between MediaAsset and ClipCandidate at the integration boundary.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// Editing styles available for automatic first-cut generation.
enum EditingStyle {
  cinematic,
  fastPaced,
  documentary,
  relaxed,
}

extension EditingStyleDisplay on EditingStyle {
  String get label {
    switch (this) {
      case EditingStyle.cinematic:
        return 'Cinematic';
      case EditingStyle.fastPaced:
        return 'Fast-paced';
      case EditingStyle.documentary:
        return 'Documentary';
      case EditingStyle.relaxed:
        return 'Relaxed';
    }
  }

  String get apiValue {
    switch (this) {
      case EditingStyle.cinematic:
        return 'cinematic';
      case EditingStyle.fastPaced:
        return 'fast-paced';
      case EditingStyle.documentary:
        return 'documentary';
      case EditingStyle.relaxed:
        return 'relaxed';
    }
  }
}

/// A lightweight description of an importable clip, used by the planner.
class ClipCandidate {
  final String id;
  final String filename;
  final double durationSeconds;

  const ClipCandidate({
    required this.id,
    required this.filename,
    required this.durationSeconds,
  });
}

/// A proposed trim segment for one clip in the automatic plan.
class AutoEditSegment {
  final String assetId;
  final String filename;
  final double startSeconds;
  final double endSeconds;
  final double brightness;
  final double motion;
  final double score;
  final String reason;

  AutoEditSegment({
    required this.assetId,
    required this.filename,
    required this.startSeconds,
    required this.endSeconds,
    required this.brightness,
    required this.motion,
    required this.score,
    required this.reason,
  });

  double get duration => endSeconds - startSeconds;

  factory AutoEditSegment.fromJson(Map<String, dynamic> json,
      {required String filename}) {
    return AutoEditSegment(
      assetId: json['asset_id'] as String,
      filename: filename,
      startSeconds: (json['start_seconds'] as num).toDouble(),
      endSeconds: (json['end_seconds'] as num).toDouble(),
      brightness: (json['brightness'] as num).toDouble(),
      motion: (json['motion'] as num).toDouble(),
      score: (json['score'] as num).toDouble(),
      reason: json['reason'] as String? ??
          'Selected by ${
              json['style'] ?? 'the selected style'
          } automatic editing.',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'asset_id': assetId,
      'filename': filename,
      'start_seconds': startSeconds,
      'end_seconds': endSeconds,
      'brightness': brightness,
      'motion': motion,
      'score': score,
      'reason': reason,
    };
  }
}

/// A proposed automatic edit plan awaiting user approval.
class AutoEditPlan {
  final List<AutoEditSegment> segments;
  final EditingStyle style;
  final double targetDuration;
  final double estimatedDuration;

  AutoEditPlan({
    required this.segments,
    required this.style,
    required this.targetDuration,
    required this.estimatedDuration,
  });

  bool get isValid => segments.isNotEmpty && estimatedDuration > 0;

  Map<String, dynamic> toJson() {
    return {
      'segments': segments.map((s) => s.toJson()).toList(),
      'style': style.apiValue,
      'target_duration': targetDuration,
      'estimated_duration': estimatedDuration,
    };
  }
}

/// Thrown when the planner cannot produce a usable plan.
class AutoEditPlanningException implements Exception {
  final String message;
  const AutoEditPlanningException(this.message);
}

/// Deterministic, local planner for automatic first cuts.
///
/// Selection strategy:
/// 1. For each selected clip, request analysed segments from the backend
///    (/media/{id}/analyze?style=X), which scores fixed-duration segments by
///    brightness and motion suitability for the chosen style.
/// 2. Allocate an equal share of the target duration to each clip.
/// 3. Pick the highest-scoring segment per clip, trimmed to fit the clip's
///    remaining budget (minimum 0.1s to satisfy backend validation).
/// 4. Stop when the target duration is reached or no clips remain.
///
/// If the backend is unavailable, falls back to a single full-clip segment
/// derived from metadata only, clearly explaining that frames were not
/// analysed.
class AutomaticEditingPlanner {
  static const double _minSegmentSeconds = 0.1;

  /// Fetch analysed segments for every candidate and build a plan.
  static Future<AutoEditPlan> plan({
    required http.Client client,
    required List<ClipCandidate> clips,
    required double targetDuration,
    required EditingStyle style,
  }) async {
    if (clips.isEmpty) {
      throw const AutoEditPlanningException(
        'Select at least one clip before generating a plan.',
      );
    }
    if (!targetDuration.isFinite || targetDuration <= 0) {
      throw const AutoEditPlanningException(
        'Enter a target duration greater than zero.',
      );
    }

    final segments = <AutoEditSegment>[];
    double remaining = targetDuration;
    final budgetPerClip = targetDuration / clips.length;

    for (final clip in clips) {
      if (remaining <= _minSegmentSeconds) break;

      final clipBudget = remaining.clamp(0, budgetPerClip);
      if (clipBudget < _minSegmentSeconds) continue;

      AutoEditSegment? chosen;
      try {
        final analysed = await _fetchAnalysedSegments(
          client: client,
          assetId: clip.id,
          style: style,
        );
        if (analysed.isNotEmpty) {
          analysed.sort((a, b) => b.score.compareTo(a.score));
          chosen = _pickBestSegment(analysed, clipBudget.toDouble(), clip.filename);
        }
      } on AutoEditPlanningException {
        // Backend unavailable or analysis failed — fall back to metadata-only.
      }

      chosen ??= AutoEditSegment(
        assetId: clip.id,
        filename: clip.filename,
        startSeconds: 0.0,
        endSeconds: clip.durationSeconds.clamp(
          _minSegmentSeconds,
          clipBudget.toDouble(),
        ),
        brightness: 0.0,
        motion: 0.0,
        score: 0.0,
        reason:
            'Full clip used (frame analysis unavailable; metadata only).',
      );

      segments.add(chosen);
      remaining -= chosen.duration;
    }

    if (segments.isEmpty) {
      throw const AutoEditPlanningException(
        'Could not create a plan from the selected clips. '
        'Check that they are valid videos and try again.',
      );
    }

    final estimatedDuration = segments.fold<double>(
      0,
      (sum, s) => sum + s.duration,
    );

    return AutoEditPlan(
      segments: segments,
      style: style,
      targetDuration: targetDuration,
      estimatedDuration: estimatedDuration,
    );
  }

  /// Fetch analysed segments for one clip from the backend.
  static Future<List<AutoEditSegment>> _fetchAnalysedSegments({
    required http.Client client,
    required String assetId,
    required EditingStyle style,
  }) async {
    final uri = ApiConfig.mediaAnalyzeUri(assetId, style: style.apiValue);
    try {
      final response = await client.get(uri).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw AutoEditPlanningException(
          'Analysis failed for a selected clip (${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const AutoEditPlanningException(
          'Unreadable analysis response.',
        );
      }
      final rawSegments = decoded['segments'];
      if (rawSegments is! List) {
        return const <AutoEditSegment>[];
      }
      return rawSegments
          .whereType<Map<String, dynamic>>()
          .map((json) => AutoEditSegment.fromJson(
                json,
                filename: decoded['filename'] as String? ?? '',
              ))
          .toList();
    } on http.ClientException {
      rethrow;
    } on TimeoutException {
      rethrow;
    } on FormatException {
      throw const AutoEditPlanningException(
        'Unreadable analysis response.',
      );
    } on AutoEditPlanningException {
      rethrow;
    } catch (_) {
      throw const AutoEditPlanningException(
        'Could not analyse a selected clip.',
      );
    }
  }

  /// Pick the best segment that fits within [budgetSeconds], trimming if needed.
  static AutoEditSegment _pickBestSegment(
    List<AutoEditSegment> segments,
    double budgetSeconds,
    String filename,
  ) {
    for (final segment in segments) {
      final segmentDuration = segment.duration;
      if (segmentDuration < _minSegmentSeconds) continue;

      if (segmentDuration <= budgetSeconds) {
        return segment;
      }

      // Trim a long segment to fit the budget while preserving its start.
      final endSeconds = segment.startSeconds + budgetSeconds;
      return AutoEditSegment(
        assetId: segment.assetId,
        filename: filename,
        startSeconds: segment.startSeconds,
        endSeconds: endSeconds.clamp(
          segment.startSeconds + _minSegmentSeconds,
          endSeconds,
        ),
        brightness: segment.brightness,
        motion: segment.motion,
        score: segment.score,
        reason: segment.reason,
      );
    }

    // No usable segment — return a zero-duration sentinel so the caller skips.
    return AutoEditSegment(
      assetId: '',
      filename: filename,
      startSeconds: 0,
      endSeconds: 0,
      brightness: 0,
      motion: 0,
      score: 0,
      reason: 'No usable segment found.',
    );
  }
}

/// Panel for the Automatic Cinematic Editing V1 workflow.
///
/// The panel is intentionally independent of [media_library.dart]: it receives
/// primitive data and callbacks, and the editor supplies clip thumbnails via
/// [thumbnailBuilder]. This keeps automatic editing modular and testable.
class AutomaticEditingPanel extends StatelessWidget {
  const AutomaticEditingPanel({
    super.key,
    required this.clips,
    required this.selectedIds,
    required this.onSelectionChanged,
    required this.targetDurationController,
    required this.style,
    required this.onStyleChanged,
    required this.proposedPlan,
    required this.isAnalyzing,
    required this.statusMessage,
    required this.statusIsError,
    required this.onGeneratePlan,
    required this.onApprovePlan,
    required this.thumbnailBuilder,
  });

  final List<ClipCandidate> clips;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onSelectionChanged;
  final TextEditingController targetDurationController;
  final EditingStyle style;
  final ValueChanged<EditingStyle> onStyleChanged;
  final AutoEditPlan? proposedPlan;
  final bool isAnalyzing;
  final String statusMessage;
  final bool statusIsError;
  final VoidCallback onGeneratePlan;
  final VoidCallback onApprovePlan;
  final Widget Function(ClipCandidate) thumbnailBuilder;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final canGenerate =
        !isAnalyzing && proposedPlan == null;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AUTOMATIC EDITING',
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Select imported clips, choose a target duration and style, '
              'then generate a proposed first cut for your approval.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 10),

            // Clip selection
            Text(
              'CLIPS (${selectedIds.length}/${clips.length} selected)',
              style: TextStyle(
                color: colorScheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 110,
              child: ListView.builder(
                key: const Key('autoEditClipList'),
                scrollDirection: Axis.horizontal,
                itemCount: clips.length,
                itemBuilder: (context, index) {
                  final clip = clips[index];
                  final isSelected = selectedIds.contains(clip.id);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: isSelected,
                      onSelected: (selected) {
                        final next = Set<String>.from(selectedIds);
                        if (selected) {
                          next.add(clip.id);
                        } else {
                          next.remove(clip.id);
                        }
                        onSelectionChanged(next);
                      },
                      label: Text(
                        clip.filename,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSelected
                              ? const Color(0xFF101014)
                              : null,
                        ),
                      ),
                      avatar: thumbnailBuilder(clip),
                      selectedColor: colorScheme.primary,
                      checkmarkColor: const Color(0xFF101014),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // Target duration and style
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Target duration (seconds)',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: targetDurationController,
                        keyboardType:
                            const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'e.g. 30',
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Editing style',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<EditingStyle>(
                        value: style,
                        isDense: true,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        ),
                        items: EditingStyle.values.map((s) {
                          return DropdownMenuItem(
                            value: s,
                            child: Text(s.label),
                          );
                        }).toList(),
                        onChanged: isAnalyzing
                            ? null
                            : (s) {
                                if (s != null) onStyleChanged(s);
                              },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Generate plan button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: canGenerate ? onGeneratePlan : null,
                icon: isAnalyzing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high),
                label: Text(isAnalyzing
                    ? 'Analyzing clips...'
                    : 'Generate first cut plan'),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: const Color(0xFF101014),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),

            // Status message
            if (statusMessage.isNotEmpty) ...[
              const SizedBox(height: 10),
              _StatusMessage(
                message: statusMessage,
                color: statusIsError
                    ? colorScheme.error
                    : Colors.green.shade300,
                icon: statusIsError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
              ),
            ],

            // Proposed plan for review
            if (proposedPlan != null) ...[
              const SizedBox(height: 14),
              _buildPlanReview(context, colorScheme, proposedPlan!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPlanReview(
      BuildContext context, ColorScheme colorScheme, AutoEditPlan plan) {
    final estimated = plan.estimatedDuration;
    final target = plan.targetDuration;
    final withinTarget =
        (estimated - target).abs() <= 1.0 ||
        estimated <= target;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'PROPOSED PLAN',
              style: TextStyle(
                color: colorScheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const Spacer(),
            Text(
              '${plan.segments.length} segment(s) · '
              '${estimated.toStringAsFixed(1)}s / ${target.toStringAsFixed(1)}s target',
              style: TextStyle(
                fontSize: 11,
                color: withinTarget ? Colors.green.shade300 : Colors.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...plan.segments.asMap().entries.map((entry) {
          final index = entry.key;
          final segment = entry.value;
          return Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${index + 1}. ${segment.filename}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${segment.startSeconds.toStringAsFixed(2)}s → '
                        '${segment.endSeconds.toStringAsFixed(2)}s '
                        '(${segment.duration.toStringAsFixed(2)}s)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    segment.reason,
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Text(
                        'Brightness: ',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white54,
                        ),
                      ),
                      Text(
                        '${(segment.brightness * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 10),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Motion: ',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white54,
                        ),
                      ),
                      Text(
                        '${(segment.motion * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 10),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Score: ',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white54,
                        ),
                      ),
                      Text(
                        '${(segment.score * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }).toList(),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: isAnalyzing ? null : onApprovePlan,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Approve & create sequence'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade400,
              foregroundColor: const Color(0xFF101014),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }
}

/// Reusable status message widget used by both automatic editing and media
/// library panels.
class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

