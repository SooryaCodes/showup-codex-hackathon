# Next for Codex — make Rep Royale REAL (demo-critical)

Do these in order on the WEB app first (judges join from a link, no install). Keep the existing UI/design (design/screens: Lobby, Countdown, Battle, Results, RepVerify). Build + verify in the in-app browser after each step.

## 1. Real camera rep counter (web)
- Use MediaPipe Tasks Vision PoseLandmarker (npm `@mediapipe/tasks-vision`, model `pose_landmarker_lite`, running mode VIDEO, GPU delegate with CPU fallback) on `getUserMedia({video:{facingMode:'user'}})`.
- Create `web/lib/reps/` with a pure, unit-tested rep state machine (no AI):
  - Squat: knee angle (hip–knee–ankle). DOWN when angle < 100°, UP when > 160°; count on DOWN→UP. Require hips+knees+ankles visibility > 0.5, else state "Get full body in frame".
  - Push-up: elbow angle (shoulder–elbow–wrist) DOWN < 90°, UP > 155°.
  - Jumping jack: wrists above shoulders + ankle spread > 1.5× hip width = OPEN; back = CLOSED; count CLOSED→OPEN→CLOSED.
  - Debounce: min 400 ms between reps; smooth angles with a 5-frame moving average.
  - Feedback strings: "Deep squat ✓", "No rep — go lower", "Full body in frame".
- Draw the live skeleton over the mirrored video on a canvas (white lines, violet joints) exactly like design/screens/Battle.dc.html and RepVerify.dc.html.
- Wire RepVerify (10 reps unlocks Day Card) and Countdown/Battle to this counter. Keep a "demo tap" fallback hidden behind ?demo=1.

## 2. Live battle with Supabase Realtime
- Use existing `battles`, `battle_participants`, `battle_invites` tables. Lobby creates a battle with a 4-letter code + QR (link `/join/CODE`). Anyone opening the link can join as guest with a display name (anonymous auth or guest row) — judges must be able to join in 10 seconds.
- Realtime channel `battle:{id}`: broadcast `{user, reps, ts}` on every rep; presence for who's in. Host starts → everyone gets 3-2-1 → 60 s timer synced from server start time.
- Results screen ranks by reps (server-verified final count written to battle_participants at end via RPC). Show winner, form %, and "Your Day Card is ready".
- Add a big-screen view `/battle/CODE/screen` (leaderboard only, large type) for the projector.

## 3. GPT (one Supabase Edge Function `buddy`)
- `captions`: 3 Day Card captions (hype/funny/savage) from stats JSON.
- `meal`: image → items with protein grams (JSON schema output).
- OpenAI key only as an Edge Function secret, never in clients.

## 4. Day Card editor
- Implement design/FILTERS.md v2 layouts Stats, Big number, Framed on the user's real photo with the "What to show" toggles (max 6), auto text color, Feed/Story sizes, download/share. See design/daycard-samples for exact target looks.

Only after web works end-to-end: port the rep counter to iOS with Vision `VNDetectHumanBodyPoseRequest` using the same thresholds.
