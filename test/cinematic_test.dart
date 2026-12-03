/// Tests for Stage 4: CinematicFinishConfig model and CinematicFinishPanel widget.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:movie_studio/editor/project_model.dart';
import 'package:movie_studio/editor/editor_panels.dart';

void main() {
  // ── CinematicFinishConfig model ──────────────────────────────────────────

  group('CinematicFinishConfig', () {
    test('defaults are all off', () {
      final c = CinematicFinishConfig();
      expect(c.letterbox, isFalse);
      expect(c.colorGrade, CinematicFinishConfig.kNone);
      expect(c.grain, isFalse);
      expect(c.fadeInSeconds, 0.0);
      expect(c.fadeOutSeconds, 0.0);
      expect(c.loudnessNormalize, isFalse);
      expect(c.hasEffect, isFalse);
    });

    test('hasEffect is true when any field is set', () {
      expect(CinematicFinishConfig(letterbox: true).hasEffect, isTrue);
      expect(CinematicFinishConfig(colorGrade: CinematicFinishConfig.kWarm).hasEffect, isTrue);
      expect(CinematicFinishConfig(grain: true).hasEffect, isTrue);
      expect(CinematicFinishConfig(fadeInSeconds: 1.0).hasEffect, isTrue);
      expect(CinematicFinishConfig(fadeOutSeconds: 1.0).hasEffect, isTrue);
      expect(CinematicFinishConfig(loudnessNormalize: true).hasEffect, isTrue);
    });

    test('toJson keys match Python model', () {
      final c = CinematicFinishConfig(
        letterbox: true,
        colorGrade: CinematicFinishConfig.kCold,
        grain: true,
        fadeInSeconds: 1.5,
        fadeOutSeconds: 2.0,
        loudnessNormalize: true,
      );
      final j = c.toJson();
      expect(j['letterbox'], isTrue);
      expect(j['color_grade'], 'cold');
      expect(j['grain'], isTrue);
      expect(j['fade_in_seconds'], 1.5);
      expect(j['fade_out_seconds'], 2.0);
      expect(j['loudness_normalize'], isTrue);
    });

    test('fromJson round-trips', () {
      final orig = CinematicFinishConfig(
        letterbox: true,
        colorGrade: CinematicFinishConfig.kNeutralFilm,
        grain: true,
        fadeInSeconds: 1.0,
        fadeOutSeconds: 3.0,
        loudnessNormalize: true,
      );
      final c = CinematicFinishConfig.fromJson(orig.toJson());
      expect(c.letterbox, isTrue);
      expect(c.colorGrade, CinematicFinishConfig.kNeutralFilm);
      expect(c.grain, isTrue);
      expect(c.fadeInSeconds, 1.0);
      expect(c.fadeOutSeconds, 3.0);
      expect(c.loudnessNormalize, isTrue);
    });

    test('fromJson with unknown grade falls back to none', () {
      final c = CinematicFinishConfig.fromJson({'color_grade': 'sepia'});
      expect(c.colorGrade, CinematicFinishConfig.kNone);
    });

    test('fromJson with null/missing values falls back to defaults', () {
      final c = CinematicFinishConfig.fromJson(null);
      expect(c.hasEffect, isFalse);
    });

    test('copyWith changes only specified fields', () {
      final orig = CinematicFinishConfig(letterbox: true, grain: true);
      final copy = orig.copyWith(grain: false);
      expect(copy.letterbox, isTrue);
      expect(copy.grain, isFalse);
    });
  });

  // ── ExportPreset.cinematic field ─────────────────────────────────────────

  group('ExportPreset cinematic', () {
    test('default ExportPreset has empty CinematicFinishConfig', () {
      final p = ExportPreset();
      expect(p.cinematic.hasEffect, isFalse);
    });

    test('toJson includes cinematic key', () {
      final p = ExportPreset();
      expect(p.toJson().containsKey('cinematic'), isTrue);
    });

    test('fromJson restores cinematic', () {
      final p = ExportPreset(
        cinematic: CinematicFinishConfig(letterbox: true),
      );
      final p2 = ExportPreset.fromJson(p.toJson());
      expect(p2.cinematic.letterbox, isTrue);
    });
  });

  // ── CinematicFinishPanel widget ──────────────────────────────────────────

  Widget buildPanel({
    CinematicFinishConfig? config,
    ValueChanged<CinematicFinishConfig>? onChanged,
    bool enabled = true,
    bool portrait = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: CinematicFinishPanel(
          config: config ?? CinematicFinishConfig(),
          onChanged: onChanged ?? (_) {},
          enabled: enabled,
          portrait: portrait,
        ),
      ),
    );
  }

  testWidgets('panel renders all controls', (tester) async {
    await tester.pumpWidget(buildPanel());
    await tester.pumpAndSettle();
    expect(find.text('CINEMATIC FINISH'), findsOneWidget);
    expect(find.byKey(const Key('cinLetterbox')), findsOneWidget);
    expect(find.byKey(const Key('cinGrain')), findsOneWidget);
    expect(find.byKey(const Key('cinLoudness')), findsOneWidget);
    expect(find.byKey(const Key('cinColorGrade')), findsOneWidget);
    expect(find.byKey(const Key('cinFadeIn')), findsOneWidget);
    expect(find.byKey(const Key('cinFadeOut')), findsOneWidget);
  });

  testWidgets('effect preview hidden when nothing is on', (tester) async {
    await tester.pumpWidget(buildPanel());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cinEffectPreview')), findsNothing);
  });

  testWidgets('effect preview shown when letterbox is on', (tester) async {
    await tester.pumpWidget(
      buildPanel(config: CinematicFinishConfig(letterbox: true)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cinEffectPreview')), findsOneWidget);
    // The preview Text (not the chip label) must mention 2.39:1.
    final previewText =
        tester.widget<Text>(find.byKey(const Key('cinEffectPreview'))).data ?? '';
    expect(previewText, contains('2.39:1'));
  });

  testWidgets('tapping letterbox chip fires onChanged', (tester) async {
    CinematicFinishConfig? result;
    await tester.pumpWidget(
      buildPanel(onChanged: (c) => result = c),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cinLetterbox')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.letterbox, isTrue);
  });

  testWidgets('disabled panel chips do not fire onChanged', (tester) async {
    CinematicFinishConfig? result;
    await tester.pumpWidget(
      buildPanel(enabled: false, onChanged: (c) => result = c),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cinLetterbox')));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('letterbox chip is disabled for portrait (9:16) exports', (tester) async {
    CinematicFinishConfig? result;
    await tester.pumpWidget(
      buildPanel(
        config: CinematicFinishConfig(letterbox: false),
        portrait: true,
        onChanged: (c) => result = c,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cinLetterbox')));
    await tester.pumpAndSettle();
    expect(result, isNull, reason: 'letterbox chip must not fire for portrait');
  });

  testWidgets('no overflow at 360px wide', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildPanel());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('effect preview lists active effects', (tester) async {
    final config = CinematicFinishConfig(
      colorGrade: CinematicFinishConfig.kWarm,
      grain: true,
    );
    await tester.pumpWidget(buildPanel(config: config));
    await tester.pumpAndSettle();
    final preview = find.byKey(const Key('cinEffectPreview'));
    expect(preview, findsOneWidget);
    final text = tester.widget<Text>(preview).data ?? '';
    expect(text, contains('Warm'));
    expect(text, contains('grain'));  // 'grain' appears only in preview, not in chip label
  });
}
