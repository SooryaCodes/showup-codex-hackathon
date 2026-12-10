# Showup — Day Card system (v2)

What serious people actually post: their **real photo**, untouched, with clean, well-set stats on top, like Strava, Nike Run Club, Apple Fitness or Hevy. Playful and AI-generated backgrounds are dropped. GPT writes words, never pixels.

---

## 1. Principles
1. **Real photo first.** No body edits, no AI backgrounds, no beauty filters.
2. **Design does the work.** Type, layout, scrims and crops, laid out by rules from your data, so it looks the same and premium every time.
3. **You choose what to show.** Every stat is a toggle. Defaults are picked smartly.
4. **One tap to post.** Smart defaults mean most people never open the editor.

---

## 2. Layouts

**Free (photo + overlay):**
| Layout | What it is | Best for |
|---|---|---|
| **Stats** | Full-bleed photo, soft bottom scrim, 2 rows × 3 stats in white (label over value) | Default for lift days |
| **Big number** | Huge streak number top-left, one stat line at the bottom | Streak days, story posts |
| **Framed** | Photo in a rounded frame on cream, "Day 23" and 3 stats underneath | Clean feed posts |
| **Minimal** | Photo only, plus one small corner tag ("Day 23 · Push") | People who hate clutter |

**Poster (cut-out of you, optional, Pro):**
| Style | What it is |
|---|---|
| **Swiss** | Solid colour field, giant number behind you, two-tone person |
| **Type** | Huge "SHOW UP." stack, lime two-tone, "DAY 23" |
| **Split** | Black-and-white you on the left, editorial stats column on the right |

---

## 3. Editor: "What to show"

Toggle chips; up to 6 at once (the layout reflows as you toggle):
- **Workout** (Push / Pull / Legs / MMA / Run): auto from your split
- **Time** (58 min): from the session timer or Apple Health
- **Top lift / PR** (Bench 62.5 kg, PR badge): from the session log
- **Reps verified** (44): from camera-counted reps, Showup's unique stat
- **Streak** (23 days)
- **Crew** (Gym Bros, or "with Rahul & Ameen")
- **Protein** (116 / 130 g)
- **Location** (gym name, city): opt-in only
- **Date / time**
- **Battle result** ("Won Rep Royale · 44 squats"): only shown after a battle

**Other controls:**
- Size: Feed 4:5 · Story 9:16 · Square 1:1
- Text colour: Auto (picks white or black from the photo's brightness under the text) · White · Black
- Units: kg / lb
- Watermark: small "showup", removable on Pro
- Crop and position: drag to reframe; face-aware default crop

**Smart defaults (no editor needed):**
- PR day → Stats with a PR badge
- Streak milestone (7, 30, 100) → Big number
- Battle win → Stats with the battle result
- Rest day / mirror selfie → Minimal
- The app remembers the last layout you picked per workout type

---

## 4. Auto quality (on device)
- **Auto scrim:** a dark gradient sized to the text block. Its strength comes from how bright the photo is where the text sits, so text always reads with no heavy fade.
- **Face-aware crop:** keep the face in the top third (Vision face rectangles). Never put text over the face.
- **Text-safe zones:** layouts check where the person is (segmentation mask) and move stats to the emptier side.
- **Hide others' faces:** blur bystanders in mirror selfies (faces not matching the main subject). On by default.
- **Straighten and level:** gentle horizon fix for mirror shots.
- **Exposure match:** a light auto-tone of the whole photo only (no skin smoothing, no reshaping).

---

## 5. GPT's role (words only)
- **Captions:** 3 options (Hype / Funny / Savage), under 60 chars, from your real stats. Tone follows Buddy's setting.
- **Highlight pick:** chooses which 3–6 stats matter most today ("PR + verified reps + streak").
- **Weekly recap text:** one line for the Sunday card.
- Never generates or edits the image.

---

## 6. Share
- Destinations: Crew (in app), Instagram Story (with link sticker), WhatsApp, Save to Photos, Copy link.
- Story export uses the 9:16 layout and leaves IG's top and bottom UI zones clear.
- Link opens a public Day Card page (web) with a "Join my crew" button, which is the growth loop.

---

## 7. More improvements (backlog)
- **Before / after:** side-by-side of Day 1 vs today, same pose, auto-aligned with body pose.
- **Crew collage:** everyone's Day Card from today in a 2×2 grid; posts when the whole crew shows up.
- **Weekly recap card:** 7 small photos plus totals (sessions, reps, protein days).
- **Reel:** Day Cards stitched with pose alignment (shoulders fixed), day counter, music; 9:16 MP4.
- **Live Activity / widget:** today's streak and "post your Day Card" on the lock screen.
- **Apple Health import:** time, heart rate and calories fill stats automatically.
- **Rep-verified badge:** a small shield icon on stats that came from the camera, so people trust them.
- **Template packs:** seasonal (New Year, Onam), event (marathon finish), sponsor challenge templates (brand revenue).
- **Privacy:** location and face blur controls; Day Cards private to crew by default.

---

## 8. Build order (hackathon)
1. Stats, Big number and Framed layouts in SwiftUI (`OverlayRenderer` → `ImageRenderer`).
2. "What to show" toggles plus auto text colour and auto scrim.
3. GPT captions (Edge Function).
4. Share sheet: save to Photos and Instagram Story.
5. Stretch: one poster style (Swiss) using the person cut-out.
