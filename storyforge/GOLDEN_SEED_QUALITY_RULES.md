# Golden Seed: quality rules (Karthik's corrections - check EVERY episode before showing him)

Karthik: "Some mistakes are redundant. Don't make me say everything again and again."
Read this list before writing a script, before planning shots, and check every still against it.

## Acting and movement
- Every action written in the script is SHOWN on screen (e.g. "Bala pats his pocket" = we see him pat the pocket; "Murugan gives money" = we see the hand give and the other hand take; a snack offered is taken, looked at or eaten).
- Walking: side view with proper steps, from a real door/edge to a real spot. A character enters ONCE; in the next shots of the same scene they are already there (no walking in twice).
- Characters talking to each other look AT EACH OTHER (heads/eyes turned toward the other person), never staring at the camera.
- Expressions match the line: confused = looks confused (raised/uneven brows, eyes up, mouth to one side, scratching head), not angry or blank.
- No unwanted swaying or random movement.

## Logic and continuity
- Keep track of WHERE every character is. Someone inside the Tree World cannot be at home in the next shot unless the story says why.
- Effects happen where their cause is: golden leaves fall near/under the tree (or inside the Tree World), not indoors at home.
- Doors and entrances: when a door opens, the characters are seen going INTO that door.
- A voice belongs to the right character (e.g. "Don't come in... she is not me" is Malli's voice from inside, not the Tree).
- Birds stand ON branches/walls with feet gripping, never hanging in the air.

## Size and scale
- Real-world sizes: a brass lamp is smaller than a child (about half a child's height); props in proportion to people.

## Voices (English)
- Tamil names and Tamil foods are pronounced the way Tamil people say them (Murugan, Valli, Kandasamy, Malli, Kaakai, vadai, payasam, sambar, murukku...). Use the Tamil pronunciation table in the voice maker; never let the English voice anglicise them.
- Tamil voices: the Episode 1 way (see CLAUDE.md).

## Before showing Karthik anything
1. Re-read this file. 2. Check stills of every shot against each rule. 3. Fix first, then show.

## The Tree's rules (series logic - every episode must obey these)
1. Golden leaves steal memories. Anything EVERYONE forgets completely is pulled into the Tree World (lost slippers, umbrellas, receipts... and Malli).
2. Inside, stolen memories float as bubbles. Popping one only LENDS the memory back; the next leaf takes it again (why Murugan remembers Valli, then forgets).
3. From the memories it steals, the tree can build a copy (the Echo / fake Malli). It only knows what was stolen, not what lives in someone's heart (the murukku with Bala).
4. When the copy walked out, the village got its memories of Malli back - but they now remember the COPY, not the real girl.
5. The real Malli stays inside because of Grandma's 60-year-old deal ("for my mother's memories, I give the child who looks like me"). She can come back only when the deal is broken - by a true memory the tree never stole (planned: Episode 5).
6. Kaakai's silver eye (from the star-gardeners) protects his memories: he is the only one who never forgets.

## Voices never change (Karthik, 26 Dec 2026)
- Every character keeps the SAME voice in every episode. Before rendering, compare each new take with that character's reference voice (Episode 1 files; Valli = her first voice) using tools/claude_scripts/vmatch.py (pitch + timbre). Reject takes that don't match; never render a voice that differs.
- Check every split line by hearing it back (transcription) - a line must sit on its own shot (e.g. "மல்லி திரும்பி வந்துட்டா" once landed on the wrong shot).

## Which voice is the reference (fixed list) - Karthik: "every voice from their first appearance episode", same modulation as Episode 1
- Episode 1 characters use their Episode 1 voice and delivery: Narrator (Charon), Malli (Leda), Bala (Achird), Grandma (Gacrux), Murugan (Fenrir), Kaakai (Algenib), Tree (Algieba + tree effect), Young Grandma (Kore). Reference files = the Episode 1 Tamil voice lines.
- Characters first seen in Episode 3 use their Episode 3 voice (Karthik's tamil_voices.zip, voice sheet episode3_tamil_voice_sheet.txt):
  - Kandasamy = Puck, "a fast-talking, cheerful, greedy Tamil moneylender, comic"
  - Valli (Murugan's wife, "wife" in Episode 3) = Aoede, a loud, sharp Tamil village wife (Episode 3 style: "a furious Tamil village wife shouting at her husband, very angry, loud and fast" - keep the same voice, tone down only when the scene is calm)
  - The look-alike girl = Leda (same as Malli)
  Reference files = the Episode 3 lines cut from that zip (ep3/vo/kandasamy_*.wav, ep3/vo/wife_*.wav, ep3/vo/girl_*.wav).
- Episode 2 voices are NOT a reference (uneven). Voices made in later episodes are never a new reference; always compare with the first appearance.

## Modulation must match the first appearance too (Karthik, 27 Dec 2026)
Check every character's pitch range (semitones, 10th-90th percentile) and speed (letters per second) against their first-appearance lines, not just the voice name.
Episode 1 Tamil standard: Malli 9.2 st / 9.8 l/s, Bala 11.8 / 10.2, Murugan 10.4 / 8.8, Kaakai 4.1 / 8.8 (flat, deadpan, slow).
Episode 4 Tamil missed it: Malli 7.7 / 13.0 and Bala 10.0 / 12.8 (too fast, too flat), Kaakai 9.6 (too lively). Fix before any render: stretch speed and scale the pitch contour (pyworld) until both are within 10%.
