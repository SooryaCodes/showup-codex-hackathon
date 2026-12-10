# Showup — hackathon day plan (Dec 11) — READ FIRST, every Codex chat

## Git rules (mandatory)
- Repo root = this folder. Commit after EVERY verified step: `git add <only your own paths>` then
  `git commit -m "<area>: <what>"` (areas: reps, battle, buddy, daycard, journey, demo, ios, crew, infra, docs).
- Never `git add -A` / `git add .`, never reset/rebase/force-push, never commit .env*, ShowupSecrets.xcconfig, node_modules, .next, DerivedData.
- `git pull --rebase` is NOT needed (single local repo). Push with `git push` after each commit if a remote exists.
- If a commit fails because of an index.lock, wait 5s and retry (other chats commit too).

## Who owns what (don't edit other owners' files)
| Owner | Paths |
|---|---|
| Chat A reps | web/lib/reps/**, web/components/PoseCamera.jsx, RepVerify camera part |
| Chat B battle | web/app/battle/**, web/app/join/**, web/lib/battle/** |
| Chat C buddy | supabase/functions/buddy/**, web/lib/buddy.js, Buddy + meal-photo wiring in food-progress.jsx |
| Chat D daycard | web/app/daycard/**, web/lib/daycard/**, web/components/daycard/** |
| Chat E journey | web/app/journey/**, web/app/meals/**, web/lib/journey/**, web/lib/quotes.js, Today-screen quote card, demo-login button + new-user onboarding in onboarding-checkin.jsx |
| Chat F ios | ios/** only |
| Soorya (manual) | supabase/migrations/*_demo_*.sql, *_social_*.sql, supabase/seed/**, web/public/demo/**, web/app/flows/social-profile.jsx (+ .module.css), web/lib/social/** — Crew, Feed, Chat, Members, Leaderboard, Discover, Profile, Settings, Paywall |

## Backend additions (applied to project slgpemmxqqpdrnubnwze)
- check_ins: + photo_path text, + weight_kg numeric, + caption text  (daily transformation photo)
- daily_quotes(id, day_of_year int unique, quote, author)  — readable by everyone
- Demo account: demo@showup.fit / ShowupDemo2026  (30 days of check-ins w/ photos, sessions, reps,
  meals+items, crew "Gym Bros" with Rahul/Ameen/Nidhi, challenges, finished battles, buddy memories, notifications)
- photo_path may be a full URL or a path starting with /demo/ (served from web/public/demo). Storage path otherwise (bucket `progress`, `meals`).

## Missing features to ship today
1. New user: sign up -> onboarding (goal, split, days/week, protein target) -> first check-in -> empty states that teach.
2. "Try demo" button on sign-in -> logs into demo account, everything preloaded.
3. Journey: daily photo grid (all days), tap day -> photo + workout + meals + note; Compare (pick 2 days, side-by-side + slider), weight/streak chart.
4. Meals history by day with macros totals vs target.
5. Daily quote card on Today (from daily_quotes by day of year).
6. Real images everywhere (no blank thumbnails), no overlapping header/status bar on iOS.
