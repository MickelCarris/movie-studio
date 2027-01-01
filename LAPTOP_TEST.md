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

## 5. Still-image clips (still-motion-stage1)

The backend real-FFmpeg tests (28 tests) already passed on the laptop with
libopenh264 — the still-render tests are in `backend/test_still_motion.py` and
run as part of step 1 above.

**Upload a PNG or JPG to the editor:**
1. In the Media Library, press **+ Add media** and pick a PNG or JPG photo.
   The thumbnail should appear in the library.
2. Drag the image into the sequence (or add it via Movie Brain). Its duration
   should default to **4 s** in the trim panel.
3. In the clip effects panel check that:
   - Speed/reverse controls are hidden.
   - A **Camera move** dropdown shows None / Slow zoom in / Slow zoom out /
     Pan left / Pan right.
4. Set the camera move to **Slow zoom in**, then press **Export MP4**.
   Watch the terminal for the zoompan filter. The exported video should show
   the image growing slowly over 4 s.

**Movie Brain with a still image:**
5. Type *show harbour.png for 5 seconds with a slow zoom in* (use a filename
   that exists in your library). The plan should say "Show 'harbour.png' for
   5.0 seconds with slow zoom in". Press **Confirm**. The image appears in
   the sequence with the right duration and camera move.
6. Export. Check that the video plays the still with a slow zoom.

**Expected test counts (step 1):**
`backend/test_still_motion.py`: 28 tests, 0 failures.
Flutter suite: 272 tests + 1 skipped, 0 failures (the 22 new still-motion
tests are already included in the total).

## 6. Optional

- **Phone:** run `scripts\run_on_phone.ps1`, then press Play in the preview.
  video_player supports Android, but this has never been run on a phone.
- **Windows desktop app:** video_player has no Windows version, so the
  preview should say it can't play video. Chrome and Android are the
  supported places for the preview.

## 7. What to send me

- The test result lines from steps 1 and 2 (or the failing test's error).
- The scores and times from step 3.
- Anything in step 4 that looked wrong, ideally with a screenshot.
- Peak RAM during step 11.

If everything passes: back up to `D:\MovieStudio_Backups\After_Cloud_2026-11-28`
the usual way, then push from the laptop if needed (this branch is already on
GitHub).

---

# Laptop test: studio-upgrade (Stages 1–4)

Branch: `studio-upgrade`. All work was done on the laptop. These checks verify
the new features with real Ollama, Whisper and FFmpeg. About 40 minutes total.

## 0. Get the branch (1 min)

```powershell
cd D:\movie_studio
git fetch origin
git checkout studio-upgrade
git pull
flutter pub get
```

## 1. Backend tests with real FFmpeg (5 min)

In a PowerShell window with `FFMPEG_PATH`, `FFPROBE_PATH`, `WHISPER_CLI_PATH`
and `WHISPER_MODEL_PATH` set:

```powershell
cd D:\movie_studio
python -m unittest discover -s backend -p "test*.py"
```

**Expect: `Ran 205 tests ... OK`, with skips only for Whisper/Ollama tests.**
The 8 cinematic real-FFmpeg tests in `backend/test_cinematic.py` must all pass
(they're not skipped when `FFMPEG_PATH` is set). Watch especially:

| Test | Proves |
|---|---|
| `TestCinematicFFmpeg.test_neutral_film_grade` | `curves+hue+format=yuv420p` works with libopenh264 |
| `TestCinematicFFmpeg.test_all_on` | All cinematic options at once pass the encoder |
| `TestCinematicFFmpeg.test_warm_grade`, `test_cold_grade` | `colorbalance` works with libopenh264 |

If any real-FFmpeg test fails, send the error lines from the output.

## 2. Flutter tests and analyze (3 min)

```powershell
flutter test
flutter analyze
```

**Expect: `+214 ~1: All tests passed!`**, `flutter analyze` 0 errors/0 warnings
(31 infos is normal).

## 3. Hand check in Chrome: Character Studio — Stage 1 & 2 (10 min)

Start the backend and app:

```powershell
cd D:\movie_studio\backend; python -m uvicorn main:app
# in another window:
flutter run -d chrome
```

Open **Character Studio** from the dashboard.

**Stage 1 — 3-column layout:**

1. At ≥ 900 px wide the screen should show three columns: **Cast** list (left),
   **Inspector** tabs (centre), **Preview** (right).
2. Narrow the browser to ~600 px. The layout should switch to a single-column
   stack (Cast → Inspector → Preview stacked vertically).
3. The 6 inspector tabs (Appearance, Personality, Background, Dialogue,
   Relationships, Notes) should switch content without scrolling out of view.
4. Create a character called **Maya**. The completeness meter should increase
   as you fill in fields. The sticky **Save** footer should appear when
   unsaved changes exist and disappear after saving.

**Stage 2 — 3D model viewer:**

5. Click the **3D Model** selector in Maya's inspector. The four sample models
   (Commander, Wanderer, Scholar, Rogue) should be listed.
6. Pick **Commander**. The right column should show a spinning 3D model
   preview in Chrome (uses `model-viewer`). On non-Chrome, an avatar fallback
   image should appear instead.
7. The model should respond to drag-to-orbit in Chrome.

## 4. Hand check: Make Film flow — Stage 3 (10 min)

Stay in the app. Open **Make Film** from the dashboard (or the navigation).

**Guided flow (8 steps):**

1. The screen should show an 8-step checklist: Story, Characters, Shot List,
   Media Import, Sequence, Edit, Export, Render.
2. Each step should have a status chip (todo/done) and a **Go** button that
   opens the matching screen.
3. Steps that are already complete (e.g. if you have a story) should show
   green automatically.

**Movie Brain `make_film` action:**

4. Open Movie Brain. Type: *make a film about a heist*. The plan should include
   a `make_film` step (not just `write_story`). Check the plan and press
   **Confirm**. The Make Film screen should open and the story step should be
   pre-populated.

## 5. Hand check: Cinematic finish at export — Stage 4 (10 min)

In the Movie Editor, import a short clip with speech, add it to the sequence,
then scroll down to **Export**.

**Cinematic Finish panel (below preset picker):**

1. The panel should show chips: **2.39:1 letterbox**, **Film grain**,
   **Loudness normalize**, and dropdowns for **Colour grade** and fade
   in/out durations.
2. Toggle **2.39:1 letterbox**. The *Applied at export* preview text should
   appear below the controls listing the active effects.
3. Set **Colour grade** to *Warm*. The preview text should update.
4. Toggle **Film grain** and set a **Fade in** of 1 second.
5. Press **Export MP4** (1080p preset). The job should complete without error.
   Open the exported file and confirm:
   - Black bars top and bottom (letterbox).
   - A warm golden tint.
   - Visible film grain over the picture.
   - The first second fades in from black.
6. Try **Neutral film** grade. The export should still succeed (this grade
   needed a `format=yuv420p` fix for libopenh264 — verify it works).
7. Enable **Loudness normalize** and add music (any audio file). Export again.
   The final mix should not clip or drop to silence.

## 6. What to send

- Test result lines from steps 1 and 2.
- Any step in 3–5 that looked wrong, ideally with a screenshot.
- For step 5, the exported file name so the export path can be confirmed.

If everything passes, back up to
`D:\MovieStudio_Backups\After_StudioUpgrade_2026-12-03` the usual way.

---

# Laptop test: studio-upgrade (Tasks 1–5)

Branch: `studio-upgrade`. All work done on the laptop. About 25 minutes total.

## 1. Backend + Flutter tests (5 min)

```powershell
cd D:\movie_studio
python -m unittest discover -s backend -p "test*.py"
flutter test
flutter analyze
```

**Backend:** 206 tests run. Known pre-existing failures: `test_neutral_film_grade`
(CRC mismatch — LGPL FFmpeg lacks libx264) and 6 `NameError: name 'request'` in
real-FFmpeg integration tests. All other tests should pass. New test to watch:
`backend/test_cinematic.py::TestCinematicFilters::test_letterbox_skipped_for_portrait`.

**Flutter:** `+225 ~1: All tests passed!`, `flutter analyze` 0 errors/0 warnings.

## 2. Hand check: Character Studio improvements (10 min)

Start the backend and app. Open **Character Studio**.

**Samples section (Task 1a):**
1. The roster should always show a **SAMPLES** section at the top with exactly
   4 entries (Zara, Callum, Unit 7, Tomás). Below it, **MY CHARACTERS** shows
   any characters you have created.
2. Delete one sample (popup menu → Delete → confirm). The entry should
   **remain visible** in the SAMPLES section (rendered from the template) and
   a **Restore samples** button should appear in the header.
3. Click **Restore samples**. The deleted sample is re-saved; the button
   disappears.

**Portraits (Task 1b):**
4. The 4 sample avatar cards should show detailed drawn portraits (pilot with
   silver V-collar, fisherman with white beard, robot with optical sensors,
   explorer with wide-brim hat). Not simple colour blobs.

**3D/Blender tab (Task 1d):**
5. Click any sample, then click the **3D** tab (7th tab in the inspector).
   The tab should show the model asset path, a "Placeholder geometry" note,
   Blender status "not found", an **Open Blender** button (shows "not installed"
   snackbar), and a blocked-features list.
6. The same 3D tab must appear in the narrow layout (browser < 900 px).

**Placeholder model chip (Task 1c):**
7. The 3D stage panel (right column, wide layout) should show a **Placeholder
   model** chip overlay in the top-right corner of the model viewer.

## 3. Hand check: Make Film real status (Task 2, 5 min)

Open **Make Film** from the dashboard.

1. Without any project data, the header should read **0 of 8 steps done**.
   No "Mark done" or "Reset" buttons should be visible anywhere.
2. Write a short story in **Story Writer** (Movie Brain → "write a story about
   a lighthouse keeper"). Switch back to Make Film: step 1 (Write the Story)
   should now show a green **Done** badge and the count becomes **1 of 8**.
3. Open **Character Studio** and create a character. Switch to Make Film: step 2
   (Create Your Cast) should flip to Done.

## 4. Hand check: letterbox disabled for 9:16 exports (Task 3, 5 min)

In the Movie Editor, import any clip. Under **Export**, set **Aspect** to **9:16
(shorts/portrait)**. Scroll to the **Cinematic Finish** section.

1. The **2.39:1 letterbox** chip should appear **greyed out** (disabled).
   Hover over it; a tooltip should say something about portrait exports.
2. It must not be tappable: clicking it should do nothing.
3. Switch back to **16:9**. The letterbox chip should become enabled again.

## 5. What to send

- Test result lines from step 1.
- Any step in 2–4 that looked wrong, ideally with a screenshot.

---

# Laptop test: overnight-kaggle-auto (Kaggle automation Stage 1)

Branch: `overnight-kaggle-auto`. Built in the cloud (no real Kaggle, Whisper, or Ollama calls).

## Real Kaggle end-to-end check (30–60 min, needs internet + Kaggle account)

This is the one check that cannot be done in the cloud. Do it once you have a free Kaggle
account with phone verification and GPU hours available.

### 0. Get the branch (2 min)

```powershell
cd D:\movie_studio
git fetch origin overnight-kaggle-auto
git checkout overnight-kaggle-auto
git pull
pip install -r backend\requirements.txt   # adds kaggle>=1.5.12
flutter pub get
```

### 1. Backend + Flutter tests (5 min)

```powershell
python -m unittest discover -s backend -p "test*.py"
flutter test
flutter analyze
```

**Backend:** expect **244 tests OK** (12 skipped — Whisper/Ollama; new Kaggle tests use mocks, all pass).
**Flutter:** expect **+234 ~1: All tests passed!**, `flutter analyze` 0 errors/0 warnings (32 infos).

### 2. Auth check (2 min)

Start the backend (`cd D:\movie_studio\backend; python -m uvicorn main:app`), then in another window:

```powershell
# Option A: set env var (new token style)
$env:KAGGLE_API_TOKEN = Get-Content "$env:USERPROFILE\.kaggle\kaggle.json" -Raw

# Then hit the auth endpoint:
curl http://127.0.0.1:8000/render/kaggle/auth
```

**Expect:** `{"found":true,"method":"KAGGLE_API_TOKEN env var","username":"<your username>","kaggle_version":"..."}`

If `found` is false, follow the `instructions` field to set up credentials.

**If kaggle package < 1.5.12** the auth check will say the version is old; run:
```powershell
pip install "kaggle>=1.5.12,<2"
```

### 3. Auto-render from Make Film screen (20–40 min)

Start the backend and app (`flutter run -d chrome`). Open **Make Film**.

1. In step 4 (Build the Render Package), the **Auto Render (Kaggle)** panel should appear.
2. Click **Check Kaggle credentials**. The panel should show your Kaggle username or tell you exactly what to fix.
3. After credentials are found, click **Start auto render** (needs at least 1 shot in the shot list; use the **Test film** button first to generate a 3-shot package, or write a story + generate shot list).
4. The panel should change to "Pushing render notebook to Kaggle…", then "Queued on Kaggle…".
5. The kernel should appear in your Kaggle account as `YOUR_USERNAME/movie-studio-render`.
6. Wait for the render to complete (each shot takes ~5 min; dry-run mode finishes in ~1 min — you can set `MOVIE_STUDIO_DRY_RUN=1` in the Kaggle kernel to test quickly).
7. When the status changes to "complete", the app should auto-download and import the clips.
8. The clips should appear in the media library.
9. **Restart the app** while the render is running (status = "running"). After restart, the Make Film screen should resume polling automatically (kernel_ref is saved in the project).

### 4. Error cases to try

- **No credentials**: unset KAGGLE_API_TOKEN before step 2. The auth panel should show instructions, not a crash.
- **Quota exceeded** / **no GPU**: the error message should say "quota exceeded" or "no GPU", not a stack trace.

### 5. What to send

- Result of step 1 (test lines).
- Screenshots of steps 2–4 (auth check, running status, final import).
- Whether step 9 (restart resume) worked.
- Any error messages that appeared (should be plain English, not Python tracebacks).

---

# Laptop test: music-pack-v1

Branch: `music-pack-v1`. Built on the laptop. Tests are mocked (no audio files committed). These checks need real FFmpeg and the actual `D:\MovieStudio\music_pack` folder.

## 1. Create a sample pack (5 min)

```powershell
# Create the folder and a sample track (CC0 from freesound.org, for example)
New-Item -ItemType Directory -Force D:\MovieStudio\music_pack
# Copy one real .mp3 there named e.g.:  calm_morning_mist.mp3
# Then create the licence register:
$csv = "file,source,licence,url,date_added,attribution_required`n"
$csv += "calm_morning_mist.mp3,freesound.org,CC0,https://freesound.org/...,2026-12-05,no"
$csv | Out-File -FilePath D:\MovieStudio\music_pack\licence_register.csv -Encoding utf8
```

```powershell
$env:MOVIE_MUSIC_PACK_DIR = "D:\MovieStudio\music_pack"
```

## 2. Run the backend tests (2 min)

```powershell
cd D:\movie_studio
python -m unittest backend.test_music_pack -v
```

All tests should pass (they use temp dirs, no real audio needed).

## 3. Check the endpoint (1 min)

```powershell
# Backend must be running
Invoke-RestMethod http://localhost:8000/music_pack | ConvertTo-Json
Invoke-RestMethod http://localhost:8000/music_pack/register | ConvertTo-Json
Invoke-RestMethod http://localhost:8000/audio | ConvertTo-Json
```

- `/music_pack` should list `calm_morning_mist.mp3` with `licensed: true`.
- `/audio` should include the pack track alongside any uploaded music.

## 4. Try auto_music via Movie Brain (5 min)

In the Flutter app, open Movie Brain and type:

> add calm music

The plan should show **"Add 'calm_morning_mist.mp3' as background music at 40%."**  
Press Confirm. The music bar should appear in the editor.

## 5. Try a blocked track (2 min)

Copy another .mp3 to `D:\MovieStudio\music_pack\happy_dance.mp3` but do NOT add it to the register. Type:

> add happy music

The app should say something like: *"There are no licensed music pack tracks for the 'happy' mood yet."*

## 6. What to report

- Output of step 2 (all pass / any fail).
- JSON from step 3 (confirm pack track appears in `/audio`).
- Screenshots of steps 4–5 (plan panel + result).
- Any error messages (should be plain English, not stack traces).

---

# Laptop test: still-image clips with camera moves (still-motion-stage1)

Branch: `still-motion-stage1`. Built and tested on the laptop with real FFmpeg (libopenh264).
Backend 295 tests pass; Flutter 272 tests pass.

## 1. Backend test (1 min)

```powershell
cd D:\movie_studio
python -m pytest backend/test_still_motion.py -v
```

Expect 28 passed (the 6 real-FFmpeg render tests run because FFMPEG_PATH is set).

## 2. Upload a still image in the editor (2 min)

1. Start the backend: `python -m uvicorn main:app` from `backend/`.
2. Open the app in a browser (`flutter run -d chrome` or the web build).
3. Open the Movie Editor and drag a `.png` or `.jpg` onto the library panel (or use the + button).
4. The image should appear in the library with a thumbnail and duration shown as **60 s** (max editable).
5. Add it to the sequence. Its clip tile should show duration defaulting to **4.00 s**.

## 3. Camera move in the clip panel (2 min)

1. Click the clip effects button on the still-image clip in the sequence.
2. The panel should show **Camera move** (not Speed/Reverse) with options:
   None / Slow zoom in / Slow zoom out / Pan left / Pan right.
3. Set it to **Slow zoom in**. The summary chip should update.
4. Set duration to 5 s.

## 4. Export with a camera move (3–5 min)

1. Export the sequence (at least the still-image clip, optionally with a video clip before/after).
2. Open the exported file in a video player. The still image should slowly zoom in over 5 s.
3. Try **Pan right** and re-export. The image should move right to left.

## 5. Movie Brain keyword fallback (1 min)

Type (offline, no Ollama needed):

```
show harbour.png for 5 seconds with a slow zoom in
```

A plan step "Show 'harbour.png' for 5 seconds with slow zoom in." should appear in the
Confirm/Cancel dialog (replace `harbour.png` with an image you have in the library).

## 6. Movie Brain via Ollama (2–3 min)

With Ollama running (`ollama serve`), type the same instruction. The AI should return
`add_still` with `move: zoom_in` and show the same plan.

## 7. What to report

- Result of step 1 (test lines: should be 28 passed).
- Whether the thumbnail appeared in the library (step 2).
- Whether Camera move dropdown appeared instead of Speed/Reverse (step 3).
- Whether the exported video showed the zoom / pan correctly (step 4).
- Whether the keyword fallback fired (step 5).
- Whether Ollama returned add_still (step 6).

---

# Laptop test: voice synthesis, Kaggle banner, file menu fixes (integration branch, 2026-12-06)

Branch: `integration`. All built in the cloud. Laptop has real Edge-TTS (needs internet for first synthesis).

## 1. Install edge-tts (1 min)

```powershell
cd D:\movie_studio\backend
pip install "edge-tts>=6.1,<7"
```

## 2. Backend tests (3 min)

```powershell
cd D:\movie_studio
python -m unittest discover -s backend -p "test*.py"
```

**Expect: 15 more tests than before (test_voice.py), all pass.** Voice tests are fully mocked — no network.

## 3. Voice Synthesis UI (2 min)

1. Start backend: `cd D:\movie_studio\backend && python -m uvicorn main:app`
2. Open app: `flutter run -d chrome`
3. Click **Audio** tab → **Voice Synthesis** sub-tab
4. Check: orange TEST/unofficial warning banner visible
5. Select "Tamil — Female (Pallavi)", type "வணக்கம்", click Generate
6. Expect: MP3 download link appears (takes ~2–5s, needs internet)

## 4. File menu (1 min)

- File → Import Media → Media screen opens + file picker fires
- File → Import Audio → Audio screen opens + file picker fires
- File → Export Movie → Editor screen opens
- Help → Keyboard Shortcuts → shortcuts dialog opens
- Help → About → about dialog opens

## 5. Kaggle status banner (requires active render)

If a Kaggle render is running (kernel pushed from Make Film step 4):
- A slim coloured banner should appear below the tab bar on every screen
- Tap it → navigates to Make Film screen
- × button dismisses it
- Status updates every 30s poll (queued=grey, running=green spinner, error=red)


## 6. add_voiceover Movie Brain action (3 min)

1. Start backend + app
2. Open Movie Brain panel (icon top-right or bottom-sheet)
3. Type: "add Tamil voiceover saying வணக்கம்"
4. Expect: plan shows one step "Synthesise voiceover: "வணக்கம்"" with Confirm button
5. Confirm → watch Audio tab: new entry "VO – வணக்கம்" (or similar) appears
6. Result message should mention "Edge-TTS is an unofficial API (TEST) — not for monetised uploads"
7. Type: "add English voiceover for Guy saying In a world where nothing is impossible"
8. Expect: plan step uses en-US-GuyNeural voice

**Expect: flutter test passes (voiceover_test.dart 7 tests).  
Backend test_voice.py 15 tests pass (mocked — no network needed).**

## Golden Seed app: everything from the script (branch `golden-seed-app`, 2026-12-27)
Checked in the cloud: 48 tests, a 38 s test film, and all 78 Episode 5 shots
identical to before. NOT checked there: real Gemini answers, real voices, a phone.
On the phone:
1. Your episodes -> New episode. Paste a script with a CHARACTERS line for someone
   new, e.g. `- Tiko - small alien, orange skin, one big eye`. Tap **Make everything**.
2. "New in this script" opens and shows Tiko. Try **Change** ("red scarf"), then **Approve**.
3. A new place (`SCENE 1 - Day. School classroom.`) is drawn by Gemini; approve or skip it.
4. After **Continue**: English film, Tamil film, two thumbnails, `... - YouTube.txt`.
5. If the free Tamil limit runs out, tap **Make everything** again later: the finished
   English film is kept and only the Tamil one is made.
6. Next episode: Tiko is not asked for again and looks and sounds the same.

## Golden Seed app: draws from real photos, moves like the real thing (2026-12-28)
Checked in the cloud: tests, a 28 s film of six examples, Episode 5 shots unchanged.
NOT checked there: Gemini's real drawings from photos, and the phone.
On the phone:
1. Drawings page: mango, banana leaves, snake, fish, auto and light-post are there, moving.
2. Thing -> `peacock` -> Draw it: "Looking for photos", "Drawing", "Checking". Then try "Draw from my own photo".
3. Script lines: `[An auto stops near Bala]`, `[A snake slithers past Malli]`, `[A fish swims across]`.

## Golden Seed app: last gaps (2026-12-28)
NOT checked in the cloud: real Gemini answers, real voices, the phone.
1. New episode with an empty script -> **Write from an idea** -> Apply -> **Make everything**.
2. Each film also gets `... - Short.mp4` (20-50 s, vertical), made from the same voices.
3. `- Kili - a green parrot, naughty` in CHARACTERS: "Looking for a photo of a real parrot bird".
4. `[Grandma chases Bala]`, `[Bala rides the bicycle]`.

## Golden Seed app: new look and exact acting (2026-12-28, night)
Checked in the cloud: 57 tests, a 51 s film (test tones, no voices). NOT checked: the phone (speed, heat, memory), real voices.
1. Re-plan an old episode: conversations show both people, then over the shoulder; hugs, bites and 55+ other actions are acted.
2. "Script check" lists any part of a line that is left out. Nothing is dropped silently.
3. Notes beside a name: `Bala (shocked, zoom in): ...`, `Malli (whispers): ...` (also used for the Tamil voice).
4. Backgrounds are painted in layers (2.5D). Note how long a 1-minute film takes and the phone's temperature.

## Story moments and the last old-look places (2026-12-28, script-alone → golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Open an Episode 4 script and plan it: no "has no acting" notes should appear.
2. Make the film (or part 2 only). Check these lines against the picture: Kaakai lands on the
   counter, Valli pulls Murugan by the towel, everyone goes in through the tree door, Bala hugs the
   heap of snacks, the clapping game, the look-alike a beat late, bubbles bursting, both girls
   falling, the closing door, no shadow, golden eyes, banging behind the bark.
3. Names in the floating bubbles and the ₹ sign are readable (no empty boxes).
4. Shop, Murugan's house, Malli's house at night, Tree World and the tree door use the new painting.
5. Note the time per minute of film and whether the phone gets hot.
Checked in the cloud only: drawings, planning and a silent clip. Not checked: real voices, Gemini, phone speed.

## Any action by script: the stage, weather and Watch first (2026-12-28 night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Paste a new script and tap "Watch first (no voices)": the film plays at once. Note if it stutters.
2. Lines to try: Grandma chases Bala with a broom; Murugan slips on a banana peel; Kaakai steals
   Murugan's towel and flies away; Bala climbs the coconut tree; Malli digs the ground and finds a
   golden seed; It starts to rain and they run under a tree (rain must stay until the scene ends).
3. An action the app does not know ("Malli gets angry and stamps her foot") must appear under
   "New in this script", made by Gemini, moving, with Approve / Change / Skip.
4. In Watch first tap "Act this differently" on one line, approve, and see the new acting play.
5. Over-the-shoulder shots: Murugan, Kandasamy, Grandma and Bala show their own heads (no braids).
Checked in the cloud only: drawings, planning, mocked Gemini. Not checked: real Gemini answers, voices, phone speed.

## Painted characters and mystery/horror tools (2026-12-28 late night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Watch first: characters are shaded (hair strands, soft edges), same faces, clothes and colours as before.
   If one looks different from its design, say which one and in which shot.
2. Note minutes of making per minute of film, and heat (painting adds a little work).
3. Scene line "SCENE 1 - Night. The lane. Horror." with: Fog rolls in / A shadow moves behind Malli /
   The door creaks open by itself / A hand comes out of the tree and grabs Bala. Is it bright enough on the phone?
4. Listen: whispers, heartbeat, the sudden fright sound. Not too loud against the voices?
Checked in the cloud only: pictures, planning, one silent-voiced test film with its sounds (not judged by ear).

## Scary music (2026-12-29, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Make a film with a "Horror" scene. On the phone's own speaker: is there a real tune, does it climb, go quiet and strike with the fright?
2. Is every voice still easy to hear over it?
3. Put [Chase music], [Sad music] and [Music stops] on their own lines: the music changes there, and the lines are not shown or spoken.
Checked in the cloud only by measurement (levels, timing, phone range); nobody has judged it by ear yet.

## Whole stories, stolen shadows and the Director (2026-12-29 night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Paste storyforge/scripts/samples/shadow_story.txt, tap "Watch first": every line has its picture; Copy is never asked for as a new character.
2. Paste samples/well_story.txt: only Meena is asked for. After approving her, Watch first.
3. With the Gemini key and internet: "The Director checks every line…" appears once. Look at the card "The Director corrected N lines":
   are its corrections right? Undo one: the app's own reading comes back. (Real Gemini answers were never seen in the cloud.)
4. Flight mode: the film can still be made, with a note that the Director did not check it.
5. Are the night shots at the tree bright enough on the phone?
Checked in the cloud only: planning, pictures, mocked Gemini answers, one film without voices.

## Human hands and arms (2026-12-29 late night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Watch first with a talking scene: hands move with the phrases, mostly one at a time, and rest between them.
2. Lines to try: Malli waves / Bala gives the murukku to Malli / Bala claps / Grandma prays / Malli hugs Grandma /
   Malli covers her mouth / Bala points at the sky / Malli taps Bala on the shoulder.
   Does any arm look too long, broken or too stiff? Note the line and the shot.
3. Minutes of making per minute of film: about as before?
Checked in the cloud only: pictures and test films without real voices.

## Clothes, hair and body weight (2026-12-29 night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Watch first with: Malli runs across the square / Grandma walks across the square / Murugan dances / Bala jumps with joy.
   Braids, skirt, saree, veshti and towel trail, swing on and settle; feet do not slide.
2. Does any cloth jump, shake or show a leg through it? Note the line and the shot.
3. Winding back and forth in the preview: the clothes should not jump about.
4. Minutes of making per minute of film: about as before? (In the cloud it was the same.)
Checked in the cloud only: pictures, measurements and test films without real voices.

## New clothes, hair and jewellery (2026-12-30, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Watch first with Malli dancing, running and sitting: is the dress slow and heavy enough now?
2. Look at all four, front, side and back: silk with borders, saree pleats and pallu, shirt with collar and pocket, shorts, plaits.
   The four kept their colours; Malli's dress is longer (below the knee) by the user's wish for a better dress.
3. A new character in the script gets the same kind of clothes in its own colours.
4. Minutes of making per minute of film, and heat.

## Natural faces, places and animals (2026-12-30, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Look closely at a talking close-up of each of the four: eyes, brows, lips, hair, neck. Do they still feel like the same four people?
2. Places: square, lane, forest, kitchen, well at night: natural colours, moving grass, no hard lines.
3. Kaakai standing and flying. Animals have fur and feathers, but their body shapes are still simple.
4. The first film after installing paints the places again: how long is that wait?
5. Minutes of making per minute of film, and heat (about 7% slower in the cloud).

## Natural hands (2026-12-30 night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Watch talking close-ups of all four: fingers move one after the other, the palm turns, the elbow hangs at the side, "I" goes to the own chest.
2. [Bala claps], [Grandma prays], [Malli waves], [Malli covers her mouth], [Malli hugs Grandma]: palms meet, thumbs on the proper side.
3. Does an elbow or a hand ever jump, tear or show a ball? Note the line and the shot.
4. Minutes of making per minute of film: about as before?
Checked in the cloud only: pictures, measurements and test films without real voices.

## Cute faces again (2026-12-30 late night, golden-seed-app)
On the phone (install over the old app; never uninstall it, that deletes films):
1. Talking close-ups of all four, front and side: big round eyes, soft brows, small nose, rosy cheeks. Cute enough? Still the same four people?
2. Moods follow the words: warm lines smile, ordinary lines are calm, trouble looks worried or angry. Note any line with the wrong face.
3. Covering the mouth, hugging, running from the side: heads are a little bigger now.
Checked in the cloud only: pictures, tests and a test film without real voices.

## Faces like the user's Gemini pictures (2026-12-30, 22:30, golden-seed-app)
Measured from the Gemini thumbnail (Malli and Bala only; Grandma and Murugan follow the same style, no picture of them was here).
On the phone (install over the old app; never uninstall it, that deletes films):
1. Compare Malli and Bala with the Gemini picture: face shape, eyes, brows, nose, smile, hair. What is still different?
2. Do Grandma and Murugan look like their own Gemini pictures?
3. Side view, turned heads, covering the mouth, hugging. 4. Minutes of making per minute of film.
Checked in the cloud only: pictures, tests and a test film without real voices.

## Gemini pictures as shots, and lips from the words (2026-12-31, golden-seed-app)
Episode page > "Use Gemini pictures": one ready text per needed picture, choose the picture, the face is found, the app makes it speak, blink and move. Shots without a picture are drawn as before.
On the phone (install over the old app; never uninstall it, that deletes films):
1. Copy a text, make the picture in Gemini, choose it: is the face found? If not, do the marks drag well with a finger ("Closer")?
2. "Try": does it play smoothly? 3. A film with 2-3 pictures: lips with the real Kaggle and Gemini Tamil voices, minutes of making, heat, memory (no crash).
4. A Short and the thumbnail with pictures. 5. Drawn faces: do the lips close on m, b, p now (all films)?
Known limits: faces looking at the camera with the mouth closed; hands and legs in a picture do not move; a side face or an open mouth looks wrong.
Checked in the cloud only: tests, and one film made by the app's own film maker with synthetic English voices and two of the user's pictures.

## Walking and running seen from near (2026-12-31 night, golden-seed-app)
[Malli walks], [Bala runs]...: the camera goes along with the walker, people walk at a real pace (Grandma slower), shoulders turn against the hips, a soft stop at the end.
On the phone (install over the old app; never uninstall it, that deletes films): watch one walk of each of the four; do feet slide, does the camera jerk, is a walk to the tree still well framed?
Checked in the cloud only: 127 tests and a test film.

## Coming straight at the camera (2026-12-31 night, golden-seed-app)
[Malli walks towards us], [Bala runs towards the camera]; running away from the tree or in fear comes at the camera by itself.
On the phone: do the steps look natural, do feet and sound fit, does the figure stay sharp when near? Checked in the cloud only: 129 tests and a test film.

## The app never hangs, and faults found by drawing whole episodes (2027-01-01, golden-seed-app)
Fixed: "Grandma drops ..." made the film wait for ever; things held with shaking hands floated; a kneeling Bala had no legs; the one who faints lies in front of the one who holds; a dropped ladle lies down.
On the phone: (1) the short test script (Malli walks towards us, two lines, both run from the tree) as a Tamil film: does it finish, with voices, lips and music? Minutes, heat? (2) then a whole episode. Checked in the cloud only: 133 tests, and all 335 shots of 7 scripts drawn at three moments (no voices).
## Natural walking and running (2027-01-01, branch claude/natural-motion, from golden-seed-app)
Side view only: hips and knees now follow measured walk/run curves, a real flight phase when running, the trunk tips forward from the hips with the head level, calmer arms walking, round knees, joined shorts, the far leg a shade darker.
On the phone: [Malli walks], [Bala runs], [Murugan runs], [Grandma walks], one walk with a lamp, one in a veshti/saree. Look for sliding feet, gaps at the waist and a hand missing its lamp.
Checked in the cloud only: rendered frames of Malli walking and Bala running; test_golden has the same 15 failing tests before and after this change (they need files not in the repo or fail already).
Same branch, background: when the camera is near (walks, close shots in layered places) the sky and hills go softly out of focus; the yard's far edge is ragged with small weeds instead of a ruled line. On the phone check export time, memory and that the blur shows (it may look different on the phone's renderer).

## No silent faults (2027-01-01, golden-seed-app)
Fixed: a drawing with a name longer than 40 letters was saved and then never shown; asking Drawings for a person now offers Characters; drawings open large with Delete; damaged files are named; Grandma stopped the film when she froze, nodded, smiled, shrugged, looked up or shook her head; the face finder finds more faces and says "not found" rather than marking a wrong place; no lips are opened on a crow's beak in a picture.
On the phone (install over the old app; never uninstall it, that deletes films):
1. Drawings: is the old "- Kumar - male, human…" drawing in the list now? Tap it: large view, Delete works.
2. Type "short stout man in a suit" in Drawings: does it ask "Is this a person?"
3. An episode where Grandma nods and smiles: the film finishes.
4. "Use Gemini pictures": Malli, Bala, Murugan and close-ups of Grandma are marked by themselves? Small full-body pictures of Grandma still need the marks dragged by hand.
Checked in the cloud only: all app tests, 5 characters x 22 actions drawn, 20 measured pictures (13 found, none marked wrong).

## Depth and acting in Gemini pictures (2027-01-01, golden-seed-app)
Each chosen picture is taken apart once on the phone (people, place, depth; two small Apache 2.0 networks inside the APK, no internet). One camera moves through it, and everybody acts: turning, leaning, shoulders, breath, plaits, from the mood, words and pauses of the line. Films with pictures are made in 1920x1080. Pictures of earlier episodes can be used again.
On the phone (install over the old app; never uninstall it, that deletes films):
1. Choose one picture: seconds until it is ready? Does the app stay open (about 700 MB is needed for a moment)?
2. "Try": does it play smoothly, are hair, arms and hands cut out cleanly?
3. A film with 2-3 pictures: minutes of making per minute of film in Full HD, heat, no crash. 4. An old episode with pictures: gets depth by itself.
Known limits: nobody walks or turns to the side in a picture; the bird's beak stays shut; the place behind a person is guessed (soft); drawn shots are not changed.
Checked in the cloud only: 151 tests, 15 real pictures taken apart with the same code and networks on Linux, and a 53 s film of all six characters.

## Mouths in the right place, calm camera (2027-01-01, golden-seed-app)
Found by the user in the 53 s sample: the mouth opened at the nose (Grandma, Murugan, Bala at the wall) and the picture bent like in a lens. Now a trained face network places eyes and mouth; a face it is not sure of is shown to the user instead of guessed. One slow camera move, near and far grow together, heads keep their shape, nothing floats across faces. Pictures chosen with the build before this one: choose them again.
On the phone: choose Grandma's, Murugan's and Bala's pictures, tap Try, look at the mouth first.
Checked in the cloud only: 10 of 10 mouths right by eye (before: 6 of 10), a 15 s scene checked frame by frame.
