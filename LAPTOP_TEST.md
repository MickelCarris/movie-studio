# Laptop test: subtitles action, speed control and live preview

Branch: `claude/gracious-cannon-qpvy52`. This work was built in the cloud, where
FFmpeg was **Ubuntu's 6.1 with libx264**. Your laptop has **FFmpeg 9 with
libopenh264**, real Whisper and real Ollama, so these checks have not been run
yet. Do them in order. Heavy jobs one at a time (8 GB RAM).

About 45 minutes in total (most of it waiting for the AI check).

## 0. Get the code (2 min)

```powershell
cd D:\movie_studio
git fetch origin claude/gracious-cannon-qpvy52
git checkout claude/gracious-cannon-qpvy52
git pull
flutter pub get
```

`flutter pub get` downloads one new package, **video_player** (for the
preview). The packages go to `D:\DevCache\pub`. There are no new Python
packages.

## 1. Backend tests with your real FFmpeg and Whisper (3–5 min)

In a PowerShell window where `FFMPEG_PATH`, `FFPROBE_PATH`,
`WHISPER_CLI_PATH` and `WHISPER_MODEL_PATH` are set:

```powershell
cd D:\movie_studio
python -m unittest discover -s backend -p "test*.py"
```

**Expect: `Ran 143 tests ... OK`, with no tests skipped.** In the cloud the 2
Whisper tests were skipped.

These tests were never run with **libopenh264**, so watch them closely:

| Test file | What it proves on your FFmpeg |
|---|---|
| `backend/test_speed.py` (RealSpeedExportTests) | Slow motion doubles the length, 2× halves it, and reverse really plays backwards. |
| `backend/test_preview.py` (RealProxyTests) | The proxy is 640×360 at 15 fps with mono sound, seeking works, and the reversed proxy runs backwards. |
| `backend/test_studio.py`, `backend/test_subtitles.py` | Old features still work, and the export still uses **libopenh264**. |

If a proxy test fails, the most likely cause is openh264 rejecting `-g 15`
(the keyframe setting). Send me the error lines from the test output.

## 2. Flutter tests (3 min)

```powershell
flutter test
flutter analyze
```

**Expect: `+146 ~1: All tests passed!`.** `flutter analyze` should show
0 errors and 0 warnings (19 infos is normal).

## 3. Movie Brain with the real AI (about 20 min)

Start Ollama (`ollama serve` if the tray app gives up), then:

```powershell
python backend\brain_live_check.py --set latest
```

Score each sentence **correct**, **partly** or **wrong**, and note the time:

| # | Sentence | Correct answer |
|---|---|---|
| 1 | add subtitles | `make_subtitles`, language `auto` |
| 2 | make subtitles in English | `make_subtitles`, language `en` |
| 3 | make the second clip slow motion | `set_speed`, clip 2, speed 0.5 |
| 4 | speed up the first clip 2x | `set_speed`, clip 1, speed 2 |
| 5 | play the last clip in reverse | `set_speed`, clip 3, reverse true (speed missing or 1) |
| 6 | make clip 2 half speed and add subtitles in Hindi | `set_speed` clip 2 speed 0.5, **then** `make_subtitles` language `hi` |

Then check that the old sentences didn't get worse. The prompt is now
longer (2 new actions, 5 new examples):

```powershell
python backend\brain_live_check.py --set original
python backend\brain_live_check.py --set new
```

Last time these scored **12/12** and **8/8**, at about **20 s** per sentence.
If either score drops, or the average goes above about 25 s, tell me which
sentences changed.

## 3b. Live check: edit_character and add_character_to_scene (10 min)

These two actions have only been tested with mocked AI. Run the real Ollama check
to verify the model produces them correctly with the new field-based `edit_character`.

Start Ollama (`ollama serve`), open **Character Studio** and create a character
called **Maya**, then switch to **Scene Director** and add a scene called
**Harbour at dawn**.

Now open **Movie Brain** and type each sentence. Check the plan before confirming:

| # | Type this | Expected plan step |
|---|---|---|
| 1 | give Maya a leather jacket | `edit_character`, name `Maya`, field `clothing`, value contains "leather jacket" |
| 2 | change Maya's personality to mysterious | `edit_character`, name `Maya`, field `personality`, value contains "mysterious" |
| 3 | add Maya to the Harbour at dawn scene | `add_character_to_scene`, character `Maya`, scene `Harbour at dawn` |
| 4 | add Bob to the harbour | clarify — "Bob" not found, lists the cast |
| 5 | add Maya to the forest | clarify — scene not found, lists the scenes |
| 6 | change Maya's shoes | clarify — "shoes" is not an editable field |

For tests 1–3, **do not press Confirm** unless you want the edit applied.
Verify the plan description shows `Set [field] to "[value]"` for tests 1 and 2.

If the model uses `create_character` instead of `edit_character`, or invents a
scene name, note which sentence failed and what the AI returned.

## 4. Hand check in Chrome (15 min)

Start the backend (`cd backend; python -m uvicorn main:app`) and the app
(`flutter run -d chrome`). Open **Movie Editor**. Import two short clips
**with speech** (your own voice is best), then press **Add to sequence** on
both.

**Preview** (new PREVIEW section under the sequence):

1. Press **Play**. The first time, "Preparing a small preview copy..." shows
   for a few seconds, then the clips play one after another with sound. The
   seek bar and clock should move.
2. Open Task Manager while it plays. CPU should stay well below 100% (Chrome
   plus Python), so the laptop stays usable.
3. Drag the seek bar into clip 2 and press Play. It should start there.
4. Press **Play** a second time on the same clips. It should start at once
   (the proxies are saved in `<media folder>\<id>\proxy.mp4`).

**Speed** (clip panel, now called *Sound, speed, fades & transition*):

5. On clip 1, set **Speed** to *0.5× (slow motion)*. On clip 2, press
   **Reverse**.
6. Play the preview. Clip 1 should be slow, and clip 2 should run backwards
   with backwards sound. The total time at the right should grow by clip 1's
   length.
7. Press **Undo** twice. Both changes should go away.

**Movie Brain with the real AI:**

8. Type *make the second clip slow motion*, check the plan, then press
   **Confirm**. Clip 2's panel should show `0.5× (slow motion)`.
9. Type *make subtitles in English*. The plan should say "...offline Whisper
   in English...". Press **Confirm**. After Whisper finishes (about as long as
   the movie), the subtitle lines appear. Check that the times match the
   slowed-down clip, then play the preview to see them on the picture.
10. Press **Undo** once. The subtitles should disappear (the whole plan is
    one step).

**Export with speed and reverse:**

11. Set clip 1 to 2×, reverse clip 2 (trimmed to **20 s or less**), choose
    **1080p**, then press **Export MP4**. Watch RAM in Task Manager: reverse
    holds the clip in memory, so expect up to about 1.5 GB extra for a 20 s
    clip at 1080p. The video should play fast, then backwards, with matching
    sound.
12. Reverse a clip longer than 20 s. The panel should warn "Trim to 20 s or
    less...", and Export should refuse with the same reason.

## 5. Optional

- **Phone:** run `scripts\run_on_phone.ps1`, then press Play in the preview.
  video_player supports Android, but this has never been run on a phone.
- **Windows desktop app:** video_player has no Windows version, so the
  preview should say it can't play video. Chrome and Android are the
  supported places for the preview.

## 6. What to send me

- The test result lines from steps 1 and 2 (or the failing test's error).
- The scores and times from step 3.
- Anything in step 4 that looked wrong, ideally with a screenshot.
- Peak RAM during step 11.

If everything passes: back up to `D:\MovieStudio_Backups\After_Cloud_2026-11-28`
the usual way, then push from the laptop if needed (this branch is already on
GitHub).
