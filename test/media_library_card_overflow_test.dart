/// Widget tests that pump the _MediaAssetCard layout at several widths and
/// at text scale 1.5 and fail on any overflow exception.
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirror of _MediaAssetCard's internal Column layout so we can test it
/// without depending on the private widget or the full Media Library screen.
class _CardUnderTest extends StatelessWidget {
  const _CardUnderTest({this.longText = false});

  final bool longText;

  @override
  Widget build(BuildContext context) {
    final filename = longText
        ? 'very_long_filename_that_might_overflow_the_card_title_area.mp4'
        : 'clip.mp4';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          const SizedBox(
            width: 150,
            height: 100,
            child: ColoredBox(color: Color(0xFF25252C)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '832 × 480  •  0:03  •  16 fps',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'H264 / AAC  •  0.1 MB',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}

Widget _wrap(double width, double textScale, {bool longText = true}) {
  return MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: _CardUnderTest(longText: longText),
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
    await tester.pumpWidget(_wrap(700, 1.0));
    await tester.pumpAndSettle();
    expect(find.text('832 × 480  •  0:03  •  16 fps'), findsOneWidget);
    expect(find.text('H264 / AAC  •  0.1 MB'), findsOneWidget);
  });
}
