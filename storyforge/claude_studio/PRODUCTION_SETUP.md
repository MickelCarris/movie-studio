# Golden Seed Stories: approved production setup (19 Dec 2026)

Karthik approved this setup after The Golden Seed Episode 1 (English + Tamil),
made entirely by Claude. The StoryForge app must produce films with the SAME
voices, acting, sound effects, look and pacing, in English and Tamil.
Scripts that made the episode are in this folder (`ep1/`, `tamil/`,
`tamil_intro_outro/`). No keys, voices, media or fonts are committed.

## Voices: English (Kokoro, offline)
| Character | Kokoro voice | Speed | Notes |
|---|---|---|---|
| Narrator | am_onyx | 0.92 | light reverb |
| Malli | af_sky | 1.00 | |
| Bala | am_puck | 1.08 | |
| Grandma | bf_emma (en-gb) | 0.86 | |
| Murugan | am_fenrir | 1.00 | |
| Kaakai | bm_fable (en-gb) | 0.98 | |
| Tree | bm_george (en-gb) | 0.72 | Tree effect below |

Pronunciation (TTS text only, subtitles keep the real spelling):
`Malli` -> `Mully`, `Murugan` -> `Moorugan`.

## Voices: Tamil (Gemini TTS, user's Gemini key)
Model: `gemini-3.1-flash-tts-preview` (fallbacks: `gemini-2.5-flash-preview-tts`,
`gemini-3.8-flash-lite-tts`). Style is given as an acting instruction.
| Character | Gemini voice | Acting style |
|---|---|---|
| Narrator | Charon | deep, calm, mysterious Tamil storyteller narrating a thriller |
| Malli | Leda | curious, brave 9-year-old Tamil village girl, natural and expressive |
| Bala | Achird | friendly young Tamil boy, high childlike voice, excited and a bit scared (user picked "C") |
| Grandma | Gacrux | old Tamil grandmother, slow, warm but worried, hiding a secret |
| Murugan | Fenrir | loud, bossy but forgetful village headman, comic |
| Kaakai | Algenib | dry, sarcastic, gravelly talking crow, deadpan |
| Tree | Algieba | ancient tree, slow, deep, calm, eerie; every word clear, NOT whispering |

Free tier = 10 requests/day per model: send ALL lines of one character in one
request ("leave a two-second pause between lines"), then cut them apart with
Gemini audio alignment (`tamil/align.py`) and check each line by Gemini
transcription (`tamil/verify.py`).

Tamil script language: today's casual spoken Tamil (film style), English words
people really use written in Tamil script. Avoid words the voice can misread:
use "எதையும் நட்டு வைக்கக் கூடாது" (not நடக்கூடாது).

## Tree voice effect (both languages)
Clear but eerie: pitch/speed x13/12 lower, faint whisper layer (0.1), faint
sub-octave (0.1), short reverb (2.0 s, 20 % wet), level a bit above the other
voices (`sfx.tree_fx`). The earlier heavy whisper + long echo was not
understandable; do not go back to it.

## Picture
- Every character has ONE fixed design used in every shot (face, hair,
  clothes, colours). Same character must look identical in every scene.
- Shots 2-4 s, many camera angles: wide establishing, medium, close-up of the
  speaker for every spoken line (only the speaker's mouth moves), over the
  shoulder, close-ups of hands/objects (seed, stone, pot, photo, anklet).
- Natural poses: side view when walking/running (head and feet facing the
  direction, knees bend); Grandma sits cross-legged when cooking.
- Small details the user liked: leaf landing on a head, glow when Malli comes
  home with the seed, pot shown before Grandma, real leaf shapes, a photo
  with real content.
- Subtitles in the spoken language. Tamil text must be shaped with HarfBuzz
  (PIL with RAQM); libass in this setup broke Tamil letters.
- Slow camera push on every shot. End of an episode: hold the last shock
  image 4-5 s, darken, heartbeat thumps, fade to black.

## Sound
- No background music by default (user adds music later).
- Sound effects at the moment of each action (footsteps, anklet jingle, stone
  scrape, wing flaps + landing thud, window creak, photo click, pot bubbling,
  fire crackle, leaf chimes) plus ambience per place (crickets at night,
  birds by day, wind).
- Eerie score only under the tree, the seed and scary moments (drone,
  clashing strings, glassy tones, music box for the photo/anklet, heartbeat
  pulse, risers and hits on the shocks). No music under comedy lines.
- Everything ducks under the voices; final loudness -16 LUFS.

## Episode packaging
Intro -> title card ("EPISODE n" / series title / episode title) -> parts ->
outro. English uses the channel's own intro/outro; Tamil uses
`Golden Seed Stories Tamil - intro/outro` (rebuilt from scratch, same
animation as English: seed falls, rays, branch-by-branch growth, circle
draws, title, glitter).

## App decisions (20 Dec 2026)
- New tab "Make without Kaggle" inside the StoryForge app; the Kaggle tab stays untouched.
- Look: the exact style of Claude's Golden Seed Episode 1 (vector characters drawn in code), upgraded
  (shading, more mouth shapes, moving eyebrows, new expressions, more poses, parallax layers, better
  lighting, more effects). The Flow cut-out puppet test was rejected as too low quality.
- English voices: Kokoro offline on the phone (light/int8 model only if it sounds identical; 2 cores,
  one line at a time, cached per line, pause above ~40 C battery temp or below 20 % battery,
  "only while charging" option). Backup button: "Make voices online" = Kokoro on Kaggle CPU
  (no GPU hours), same voices.
- Tamil voices: Gemini TTS for now (user's key, batched per character). Not allowed: capturing or
  cloning Gemini voices (Gemini API terms).

## Kokoro details that matter (checked 20 Dec 2026)
- Model: kokoro-onnx 0.6.1 with model-files-v1.0 (kokoro-v1.0.onnx sha256 7d5df8ec…, voices-v1.0.bin bca610b8…).
- British voices (bf_emma Grandma, bm_fable Kaakai, bm_george Tree) use lang 'en-gb'; the rest 'en-us'.
  With this, every Episode 1 line comes out bit-identical (make_test_voices.py).

## Golden Seed app engine (storyforge/mobile/lib/golden)
- cx.dart = cairo behaviour in Flutter; art/bgs/scenes = line-by-line port of art.py/bgs.py/render.py
  (Python random reproduced exactly, so the tree and places are identical; stills 41-53 dB PSNR vs Python).
- audio.dart/episode.dart = sfx.py, score.py, tree_fx, mixer (same filters at 24 kHz).
- Whole Episode 1 Part 1 made by the engine matches the approved v4 (same length 132.57 s, same frames,
  loudness pattern 0.975 correlation). Part 2 matches too (92.87 s).
