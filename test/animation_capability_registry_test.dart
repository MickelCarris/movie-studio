import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/movie_brain/animation_capability_registry.dart';

void main() {
  group('AnimationCapabilityRegistry', () {
    test('default constructor has 15 entries', () {
      final registry = AnimationCapabilityRegistry();
      expect(registry.all.length, 15);
    });

    test('byId returns matching entry', () {
      final registry = AnimationCapabilityRegistry();
      final entry = registry.byId('create_walk_animation');
      expect(entry, isNotNull);
      expect(entry?.id, 'create_walk_animation');
      expect(entry?.name, 'Create walking animation');
    });

    test('byId returns null for unknown id', () {
      final registry = AnimationCapabilityRegistry();
      expect(registry.byId('does_not_exist'), isNull);
    });

    test('available returns entries marked available', () {
      final registry = AnimationCapabilityRegistry();
      final available = registry.available;
      expect(available.length, greaterThan(0));
      for (final entry in available) {
        expect(entry.available, isTrue);
      }
    });

    test('blocked returns entries that are blocked or unavailable', () {
      final registry = AnimationCapabilityRegistry();
      final blocked = registry.blocked;
      expect(blocked.length, greaterThan(0));
      for (final entry in blocked) {
        expect(entry.isBlocked, isTrue);
      }
    });

    test('all Blender-dependent steps are blocked by default', () {
      final registry = AnimationCapabilityRegistry();
      final blenderEntries = registry.all.where(
        (e) => e.engine == AnimationEngine.blender,
      );
      for (final entry in blenderEntries) {
        // launch_blender and blender_status may be available/unavailable
        // depending, but all modelling/rigging/animation/render must be blocked
        if (entry.id.contains('create_3d_character_model') ||
            entry.id.contains('rig_character') ||
            entry.id.contains('bind_mesh') ||
            entry.id.contains('walk_animation') ||
            entry.id.contains('create_3d_environment') ||
            entry.id.contains('setup_camera') ||
            entry.id.contains('render_animation')) {
          expect(entry.available, isFalse);
          expect(entry.unavailabilityReason, isNotNull);
          expect(entry.unavailabilityReason, contains('Blender'));
        }
      }
    });

    test('FFmpeg-dependent entries are unavailable by default', () {
      final registry = AnimationCapabilityRegistry();
      final ffmpegEntry = registry.byId('import_rendered_animation');
      expect(ffmpegEntry, isNotNull);
      expect(ffmpegEntry!.available, isFalse);
      expect(ffmpegEntry.unavailabilityReason, contains('FFmpeg'));

      final exportEntry = registry.byId('export_video');
      expect(exportEntry, isNotNull);
      expect(exportEntry!.available, isFalse);
      expect(exportEntry.unavailabilityReason, contains('FFmpeg'));
    });

    test('setBlenderAvailable(true) unblocks Blender steps', () {
      final registry = AnimationCapabilityRegistry();
      registry.setBlenderAvailable(true);
      final walkEntry = registry.byId('create_walk_animation');
      expect(walkEntry, isNotNull);
      expect(walkEntry!.available, isTrue);
      expect(walkEntry.unavailabilityReason, isNull);
    });

    test('setBlenderAvailable(false) blocks Blender steps', () {
      final registry = AnimationCapabilityRegistry();
      registry.setBlenderAvailable(true);
      registry.setBlenderAvailable(false);
      final walkEntry = registry.byId('create_walk_animation');
      expect(walkEntry, isNotNull);
      expect(walkEntry!.available, isFalse);
      expect(walkEntry.unavailabilityReason, isNotNull);
    });

    test('setFfmpegAvailable(true) unblocks FFmpeg steps', () {
      final registry = AnimationCapabilityRegistry();
      registry.setFfmpegAvailable(true);
      final importEntry = registry.byId('import_rendered_animation');
      expect(importEntry, isNotNull);
      expect(importEntry!.available, isTrue);
      expect(importEntry.unavailabilityReason, isNull);

      final exportEntry = registry.byId('export_video');
      expect(exportEntry, isNotNull);
      expect(exportEntry!.available, isTrue);
    });

    test('summary includes available and blocked sections', () {
      final registry = AnimationCapabilityRegistry();
      final summary = registry.summary();
      expect(summary, contains('Available:'));
      expect(summary, contains('Blocked:'));
    });

    test('create_character_profile is tested and available', () {
      final registry = AnimationCapabilityRegistry();
      final entry = registry.byId('create_character_profile');
      expect(entry, isNotNull);
      expect(entry!.maturity, CapabilityMaturity.tested);
      expect(entry.available, isTrue);
      expect(entry.engine, AnimationEngine.characterStudio);
    });

    test('write_story and generate_shotlist are available story/shot capabilities', () {
      final registry = AnimationCapabilityRegistry();
      expect(registry.byId('write_story')!.available, isTrue);
      expect(registry.byId('generate_shotlist')!.available, isTrue);
    });
  });
}
