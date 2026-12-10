# Showup — design handoff for Codex

Source of truth for the iOS app UI. Build the app to match these screens exactly.

## What's in this folder
- `screens/*.dc.html` — one file per screen (390×844, iPhone). Open any in a browser-like reader to see layout, copy, colors, sizes. The markup inside `<x-dc>` is the design; the `<script data-dc-script>` block holds sample data. Ignore `support.js`, `<x-dc>`, `<sc-for>`, `<sc-if>` tags — they're the design tool's runtime, not app code.
- `screens/canvas.json` — screen order and flow rows.
- `assets/` — real art: illustrations (`hero`, `flex`, `crew`, `lift`, `selfie`, `map`, `bg_pink`, `bg_violet`), meal photo + item crops, transparent 3D icons (`icon_*.png`), athlete cut-out. Put them in `Assets.xcassets`.
- `screenshots/row1–8.png` — rendered rows (older; Day Card editor, Posters, ShareSheet are newer — read their files). `daycard-samples/` — rendered Day Card outputs to match. FILTERS.md — Day Card system spec.

## Design system
- Main colors: white `#FFFFFF` screens, surface `#F4F4F3`, hero cards `#0A0A0A` with white text, ink `#0A0A0A`, secondary text `#6B6B6B`, hairlines `#E8E8E6`.
- Accent: violet `#5B3BFF` only (active states, key progress, primary highlight). Tiny data accents only: magenta `#D36BFF`, sky `#5EA8FF`, orange `#FFB23F`.
- Type: Inter Tight 600 (tracking −3%) for numbers/headlines, Inter for body. Bundle both fonts.
- Icons: SF Symbols / thin line icons at 1.75 stroke. 3D icons only as one focal accent per screen.
- Cards radius 20–24, phone screen margins 20, tap targets ≥ 44.
- Tab bar: floating black pill — Today, Royale, violet center check-in (camera), Crew, Profile. Active = white circle + black icon.

## Flows (canvas rows)
1. Onboarding: Onboarding (Welcome) → SignIn → Setup → Calibrate → JoinCrew → Main
2. Daily check-in: Main (Today) → Camera → RepVerify (camera counts 10 reps) → DayCard (editor) → Posters / ShareSheet → Posted; Notifications
3. Rep Royale: RoyaleHub → ChallengeDetail; RoyaleHub → Lobby (QR + code) → Countdown → Battle (live reps + leaderboard) → Results → DayCard; BattleHistory
4. Food & Buddy: MealCapture → Meal (photo + per-item protein) → Nutrition; Buddy → BuddyMemory; SlipRadar
5. Personal progress: Progress (Journey) → History, SessionLog, Gallery → Reel, WeeklyRecap
6. Crew: Crew → CrewFeed, CrewChat, SessionPlan, Members → MemberProfile, Pact, Leaderboard, CreateCrew
7. Discover: Discover → ActivityDetail, HostActivity
8. Profile & Pro: Profile → Paywall, Settings

Every `<a href="X.dc.html">` in a screen is a navigation link → map to the matching SwiftUI view.

## Key behaviour (from the product spec)
- Reps are counted on device with Apple Vision body pose (`VNDetectHumanBodyPoseRequest`). Plain maths decides a rep (hip below knee = down, standing = up). AI never counts reps; it only names moves and writes hype/buddy text.
- Day Card: never edit the user's photo — cut the person out with `VNGeneratePersonSegmentationRequest` and composite over a background style (Clean / Poster `bg_pink` / Sprint `bg_violet`).
- Rep Royale battles sync live through Supabase Realtime; Lobby shows a QR + 4-letter code anyone can join.
- Meal: photo → OpenAI vision via a Supabase Edge Function → items with grams of protein.
- Placeholders to replace with real data: `[YOUR GYM]`, `[MEETING POINT]`, sample names/numbers in each script block.
