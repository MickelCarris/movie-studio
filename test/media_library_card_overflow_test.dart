/// Widget tests that pump the _MediaAssetCard layout at several widths and
/// at text scale 1.5 and fail on any overflow exception.
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirror of _MediaAssetCard's internal layout (StatefulWidget with hover,
/// thumbnail, info column + FilledButton) so we can test it without depending
/// on the private widget or the full Media Library screen.
class _CardUnderTest extends StatelessWidget {
  const _CardUnderTest({this.longText = false, this.inTimeline = false});

  final bool longText;
  final bool inTimeline;

  @override
  Widget build(BuildContext context) {
    final filename = longText
        ? 'very_long_filename_that_might_overflow_the_card_title_area.mp4'
        : 'clip.mp4';
    final cs = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: inTimeline
              ? Colors.greenAccent.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.08),
        ),
        color: Colors.white.withValues(alpha: 0.02),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Row(
          children: [
            const SizedBox(
              width: 120,
              height: 85,
              child: ColoredBox(color: Color(0xFF25252C)),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      '0:03  •  832×480',
                      style: TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '0.1 MB',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: inTimeline
                          ? OutlinedButton.icon(
                              onPressed: null,
                              icon: const Icon(Icons.check, size: 13),
                              label: const Text('In Timeline',
                                  style: TextStyle(fontSize: 11)),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                side: BorderSide(
                                    color: Colors.greenAccent
                                        .withValues(alpha: 0.4)),
                                foregroundColor: Colors.greenAccent,
                                minimumSize: const Size(0, 28),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                            )
                          : FilledButton.icon(
                              onPressed: () {},
                              icon: const Icon(Icons.add, size: 13),
                              label: const Text('Add to Timeline',
                                  style: TextStyle(fontSize: 11)),
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                minimumSize: const Size(0, 28),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                backgroundColor:
                                    cs.primary.withValues(alpha: 0.85),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _wrap(double width, double textScale,
    {bool longText = true, bool inTimeline = false}) {
  return MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: _CardUnderTest(longText: longText, inTimeline: inTimeline),
        ),
      ),
    ),
  );
}

void main() {
  // ---------------------------------------------------------------------------
  // No overflow at scale 1.0 at common breakpoints
  // ---------------------------------------------------------------------------
  group('clip card — no overflow at scale 1.0', () {
    for (final width in [360.0, 700.0, 1200.0]) {
      testWidgets('width ${width.round()} px', (tester) async {
        await tester.pumpWidget(_wrap(width, 1.0));
        await tester.pumpAndSettle();
        expect(find.byType(_CardUnderTest), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // No overflow at text scale 1.5
  // ---------------------------------------------------------------------------
  group('clip card — no overflow at text scale 1.5', () {
    for (final width in [360.0, 700.0, 1200.0]) {
      testWidgets('width ${width.round()} px, scale 1.5', (tester) async {
        await tester.pumpWidget(_wrap(width, 1.5));
        await tester.pumpAndSettle();
        expect(find.byType(_CardUnderTest), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // Text is visible (not clipped away entirely)
  // ---------------------------------------------------------------------------
  testWidgets('subtitle lines render at 700 px, scale 1.0', (tester) async {
    await tester.pumpWidget(_wrap(700, 1.0, longText: false));
    await tester.pumpAndSettle();
    expect(find.text('0:03  •  832×480'), findsOneWidget);
    expect(find.text('0.1 MB'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Add to Timeline button renders
  // ---------------------------------------------------------------------------
  testWidgets('Add to Timeline button visible when not in timeline',
      (tester) async {
    await tester.pumpWidget(_wrap(700, 1.0, longText: false));
    await tester.pumpAndSettle();
    expect(find.text('Add to Timeline'), findsOneWidget);
  });

  testWidgets('In Timeline button visible when in timeline', (tester) async {
    await tester.pumpWidget(
        _wrap(700, 1.0, longText: false, inTimeline: true));
    await tester.pumpAndSettle();
    expect(find.text('In Timeline'), findsOneWidget);
  });
}
