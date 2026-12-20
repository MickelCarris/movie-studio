# Golden Seed engine tests (run on a computer, no phone needed)

A tiny Flutter package (`gtest`) with `lib/golden` linked to `storyforge/mobile/lib/golden`:

    flutter create --offline --no-pub -t package gtest && cd gtest
    ln -s <repo>/storyforge/mobile/lib/golden lib/golden
    flutter pub get --offline

- `rand_test.dart`  - PyRandom gives exactly Python's numbers.
- `stills_test.dart` - IDS=s06,s32 PART=1 flutter test test/stills_test.dart -> /tmp/dt_<id>.png;
  compare with `python3 render.py still <ids>` (ep1 scripts). Expect 40-53 dB PSNR.
- `film_test.dart`  - PART=1 makes the whole part with ffmpeg through the same pipe code the
  phone uses -> /tmp/golden_part1.mp4 (about 3 min on 2 cores).
Voice files: make them with ../ep1/make_test_voices.py (audio is never committed).
