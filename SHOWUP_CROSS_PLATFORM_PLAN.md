# Showup: Cross-Platform Product and Build Plan

## Product direction

**Showup is the fitness buddy that helps people keep showing up, brings their friends into the loop, and helps them find people to train with.**

The product is available on the web and iOS, backed by one account, one source of truth, and one set of behavior rules. The web app makes it easy for more people to try Showup from a link on the device they already have. The iOS app adds the strongest native experiences: camera capture, on-device photo processing, HealthKit, widgets, and richer notifications.

The product promise is continuity. A user can start on web, use iPhone when it is convenient, and see the same plan, check-ins, meals, crew, and buddy context on both. Web is a full product surface, not just a marketing page or an iOS download prompt.

The user’s existing full feature vision remains in scope: personal plans, Day Cards, food and workout logging, progress reels, the buddy, slip support, recaps, crews, challenges, pacts, nearby sessions, clubs, and paid sessions. The phases below sequence delivery; they do not remove features.

## Product principles

1. **Make returning easy.** A missed session should lead to a small next step, not a shame screen or a permanently ruined identity.
2. **Keep progress personal by default.** Honest photos, weight, waist, meals, and detailed workout data are private unless the user deliberately shares them.
3. **Keep both platforms useful.** Core actions work on web and iOS. Native-only features enhance the experience but do not gate the core product.
4. **Make the buddy accountable to product data.** Code computes dates, streaks, nutrition totals, and rules. The model explains, suggests, and converses; consequential changes require user confirmation.
5. **Make social accountability specific and chosen.** A small trusted crew, a relevant training overlap, or an explicit support request is more useful than a noisy public feed.
6. **Build for the user’s actual life.** Rest, travel, sickness, changing schedules, local food, and a restart after a break are normal paths through the product.

## The experience across web and iOS

| Capability | Web app | iOS app |
|---|---|---|
| Account, onboarding, profile, goals, weekly plan | Full | Full |
| Today, check-ins, workout log, meals, buddy chat | Full | Full |
| Day Card creation and sharing | Upload/camera input, render and share | Native camera, on-device person cutout, render and share |
| Progress timeline and body trends | Full, private account view | Full, with local photo index and native capture |
| Progress reel and pose alignment | View/export where supported; may use server or browser rendering | Native capture and export path |
| Crew, challenges, pacts, Wrapped | Full | Full, with native notifications |
| Discover, host, request to join | Full, responsive list/map | Full, native location affordances |
| Health data | No direct HealthKit access; manual/imported data where offered | Optional HealthKit permission and sync |
| Home screen widget | Not applicable | Today’s session and Day number |
| Push notifications | Browser support where available; email/in-app fallback | APNs |
| Offline | Cached shell and drafts, with clear sync status | SwiftData-backed plan and check-in drafts, with sync status |

Avoid a web experience that promises HealthKit, native widgets, or identical camera behavior. The web app should still support selecting or taking a photo through the browser where available and always offer upload or Clean Card alternatives. Device/browser permissions and APIs vary; feature-detect and provide a graceful fallback.

## End-to-end user flows

### A. Web visitor to first useful moment

1. Open a shareable Showup link on mobile or desktop.
2. See a clear explanation of the Day Card and consistency promise, then try a sample card or start onboarding.
3. Create an account with Apple or phone/email option as supported by the chosen auth setup.
4. Set a goal, schedule, and optional nutrition preferences. Skip sensitive fields without blocking progress.
5. Create Day 1 with a selfie upload, browser camera where available, or a no-photo Clean Card.
6. Land on Today and complete the first check-in.
7. Invite a friend or continue solo; crew participation is optional.
8. Offer “Add to Home Screen” as an optional convenience, never as a prerequisite.

### B. iOS first run

1. Onboard with the same account and plan choices as web.
2. Ask for camera access only when the user chooses to take a photo.
3. Explain private photo handling before the first capture; store honest photos locally by default and make cloud backup opt-in.
4. Render the first Clean Day Card on-device.
5. Ask for notification permission after the user understands the value and timing.
6. Offer HealthKit connection after a user asks to sync activity; manual check-ins continue to work without it.

### C. Daily check-in and Day Card

1. Today shows the planned session, time, the next two sessions, and one contextual buddy message.
2. User chooses Check in, Can’t today, or Rest day.
3. For Check in, offer training confirmation and optional photo capture. Do not require a selfie to log activity.
4. Create a card with day number, session, date, style, and streak/milestone context.
5. Let the user save privately, share to a selected crew, or export.
6. Sync card metadata and permitted media; preserve the honest original’s local/private status.

### D. Meals and nutrition

1. User photographs or types a meal.
2. Vision suggests dish names and portion sizes; the user confirms or edits.
3. Deterministic code maps confirmed ingredients to the IFCT table and calculates calorie/protein ranges.
4. Show estimates as ranges with an edit path; provide “What should I eat?” options using the user’s chosen diet and local foods.
5. Keep calorie tracking optional; allow protein-only or no-number meal logging.

### E. Workout and activity

1. Pick the planned activity or an unplanned activity.
2. Use the relevant log: sets/reps/load, MMA rounds, or distance/pace/time.
3. Save a quick completion even if detailed logging is skipped.
4. Detect personal bests in code; offer a private celebration and optional share.
5. On iOS, optionally import HealthKit workouts. Resolve duplicate entries and show the source of synced data.

### F. Get-back-on-track support

1. Rules evaluate planned sessions and user-selected context (misses, travel, rest, or a personally identified fall-off trigger).
2. Suppress repeated or poorly timed nudges; honor quiet hours and pause settings.
3. Milo sends one private message with why it appeared and one concrete next action.
4. Options include reschedule, short workout, travel mode, rest, ask a friend, or dismiss.
5. The user reviews and confirms any plan edit or crew message.
6. On return, celebrate restarting and help make the upcoming plan realistic.

### G. Crew, challenges, and pacts

1. Create a crew (2–8 members) or join by invite link/QR.
2. Set each member’s sharing controls; default to sharing today’s activity label and check-in state only where explicitly enabled.
3. View the Crew Board, answer Going/Late/Skip for planned days, and see overlapping schedules.
4. Invite a member to train together; neither member’s detailed plan is exposed beyond permitted fields.
5. Opt into roast mode individually and set crew tone; default off.
6. Join a challenge or pact with visible rules, dates, and how outcomes are calculated.
7. Review a Sunday Crew Wrapped before choosing what to share.

### H. Discover and host activities

1. Filter by activity, date/time, distance, and level.
2. View a session’s host, place, time, spots, level, and price (when paid sessions launch).
3. Request to join; host approves or declines.
4. Provide attendees only the information needed to coordinate.
5. Explicitly check in at the activity; location alone never silently marks training complete.
6. Provide report, block, and host controls as part of the initial public-session release.

### I. Sunday review and plan adjustment

1. Show completed/planned sessions, activity types, optional nutrition summary, a positive moment, and missed-session context.
2. Offer one practical change for next week, explaining why it may help.
3. Preview proposed plan changes and require confirmation.
4. Keep the personal recap private; make Crew Wrapped a separate, opt-in share.

## Feature catalogue

### Personal fitness

- Onboarding; goals for fat loss, muscle gain, consistency, or custom outcomes.
- PPL, Bro split, Upper/Lower, Home, Run, MMA, Calisthenics, and custom plan presets.
- Weekly schedule by day, activity, time, and duration; edits, rest days, travel, sick, and recovery modes.
- Today dashboard, next sessions, check-in, “Can’t today” reasons, streak freezes, and widget.
- Day Cards in Clean, Movie Poster, Fight Poster, Magazine Cover, Anime Poster, Kerala Mural, and Neon Gym styles.
- Day 7/30/60/100 milestone designs; card preview, save, and social export.
- Camera ghost outline, honest photo archive, person cutout, progress timeline, pose alignment, reels, and then-vs-now slider.
- Meal photo/text logging, confirmed portions, IFCT source, calorie/protein ranges, local meal suggestions, and protein remaining.
- Workout logs for strength, MMA, running, and custom activity; personal bests.
- Optional weekly weight/waist trends.
- Rule-based get-back-on-track support and Sunday personal recap.
- Optional Apple Health/HealthKit sync and home-screen widget on iOS.

### Buddy

- Personalized morning nudge, daily chat, meal help, travel adjustment, “what now?” support, weekly recap, and crew-aware suggestions.
- Tools for today, plan, meal log, protein remaining, card creation, slip check, crew board/checks/posts, activity search, join request, reschedule, and memory.
- Short memory facts visible and deletable by the user.
- Code-owned calculations; model output cannot determine numeric nutrition, dates, or streaks.
- Confirmation before schedule edits, posting to a crew, or sharing personal content.
- “Why this nudge?” explanation, quiet hours, notification controls, and tone setting.

### Crew and community

- Crews of 2–8 with invite links and QR joining.
- Crew Board, planned-day auto-check, overlap detection, and training-together invitations.
- Off-by-default, opt-in Gentle/Savage roast mode in English or Manglish.
- Crew streak, pacts, challenges, and Sunday Crew Wrapped.
- Discover nearby sessions; host; request-to-join; host approval; plan-matched recommendations; explicit session check-in.
- Later: clubs, recurring sessions, paid sessions, booking, and service fee.

### Supporting product features

- Account/data export and deletion controls.
- Per-data-category privacy: photos, body trend, meals, workout details, and crew visibility.
- Offline drafts and visible sync status.
- User-selected notification windows and temporary pause.
- Restart-week suggestions, shorter fallback workouts, and adjustable weekly plan intensity.
- Session host report/block and clear approval state.
- AI action history with undo for reversible changes.

## Technical architecture

### Recommended shape

- **Web:** responsive TypeScript web app (Next.js is a suitable default), installable as a PWA where supported. Mobile-first layouts should also work on desktop.
- **iOS:** SwiftUI app, using native camera, Vision, SwiftData, HealthKit, APNs, and widgets for platform-specific value.
- **Backend:** Supabase Auth, Postgres, Row Level Security, Storage, Realtime, Edge Functions, and scheduled jobs. Keep OpenAI credentials and trusted business logic server-side.
- **Shared service contract:** typed request/response schemas for the buddy and core actions. Web and iOS call the same Edge Functions and enforce the same data rules.
- **Shared domain definitions:** maintain documented enums, validation rules, and JSON schemas for goals, plans, check-ins, meals, crew visibility, sessions, and buddy actions. Generate or validate client types from the database/API contract where practical.
- **Local-first scope:** iOS caches plan and pending check-ins in SwiftData; web caches app shell and drafts. Server remains authoritative for account-wide state, crew activity, and cross-device sync.

### Data ownership and sync

Use Supabase/Postgres as the shared source of truth for account-level data. Each client has a small local cache and an outbox for pending user actions. Store event timestamps in UTC and also preserve the user’s timezone for daily grouping and scheduled nudges. Use stable IDs and idempotency keys so retries do not create duplicate check-ins, meals, or workouts.

Suggested entities retain the original schema: profiles, plan_items, checkins, selfies, meals, foods, workouts, streaks, slip_events, buddy_memory, buddy_messages, crews, crew_members, crew_checks, pacts, sessions, and session_requests. Add or clarify:

- `devices` and notification preferences per device/platform.
- `sharing_settings` for field-level visibility.
- `challenge_members` and `challenge_events` for auditable challenge progress.
- `activity_sources` or source fields for manual vs HealthKit data and duplicate handling.
- `media_assets` with owner, storage policy, consent, and deletion state.
- `buddy_actions` audit record with proposed/confirmed/completed/reverted state.
- `user_timezone_history` or effective timezone rules for travel and day boundaries.

All user-owned tables need RLS policies and cross-account access tests. Public session discovery should return only the fields necessary before approval; private host details should be restricted to approved participants. Service-role credentials must never be shipped to either client.

### Photos and Day Cards

- Honest progress photos remain on-device by default on iOS, with cloud backup opt-in. Web uploads require explicit disclosure and consent.
- Store the original and generated card as distinct assets with separate privacy rules.
- Keep the person unchanged in AI-styled cards: generate or select background art, composite the original cutout, then render vector text/graphics.
- Clean SVG card is fast, works without image generation, and is the reliable default on both platforms.
- Allow a server-rendered or browser-rendered fallback for web and an on-device Vision pipeline on iOS.
- Respect deletion requests across local indexes, object storage, thumbnails, and generated outputs.

Apple documents person segmentation and human body-pose requests through Vision; the iOS implementation should be validated on real devices and varied photo conditions. HealthKit is a native Apple platform integration, so keep it as an iOS capability and provide manual check-ins on web. [Apple Vision](https://developer.apple.com/documentation/Vision), [Apple HealthKit](https://developer.apple.com/documentation/healthkit)

### Buddy execution and proactive jobs

- Edge Function validates the signed-in user and dispatches allowed tools.
- Each tool enforces user/crew authorization independently; never trust user IDs supplied by the model.
- Deterministic functions compute targets, streaks, eligibility, and session fit.
- Model returns structured proposals; the app renders confirmations for state-changing actions.
- Scheduled jobs call deterministic rule checks first, then request concise copy only when a notification should actually be sent.
- Add per-user rate limits, retry handling, idempotency, prompt/tool versioning, and cost tracking.
- Avoid scheduled jobs for users in quiet hours, paused mode, or a relevant rest/travel state.

Supabase provides JavaScript and Swift client libraries, so the web and iOS apps can use the same backend while keeping native UI and device features. [Supabase client libraries](https://supabase.com/docs/guides/api/rest/client-libs), [Supabase Swift](https://supabase.com/docs/reference/swift/v1)

## Delivery phases

Every phase produces a usable web path and a corresponding iOS path; platform-specific polish follows shared behavior.

### Phase 0 — Product and design contract

- Define account roles, data visibility, day-boundary/timezone behavior, and check-in semantics.
- Establish shared navigation and component contracts with the design work already in progress.
- Agree on type scale, colors, spacing, controls, card dimensions, empty/error/loading states, and accessibility behavior with the designer.
- Create a design handoff checklist: mobile web, desktop web, iOS, loading, offline, denied permissions, empty state, and long-text/localization cases.
- Confirm the mascot direction and name availability separately before public launch.

### Phase 1 — Shared foundation and first-use loop

- Supabase schema, RLS, auth, profile, plan, check-in, and device model.
- Responsive web app: onboarding, Today, plan editing, check-in, Clean Day Card, account settings.
- iOS shell: same onboarding and Today flow, native camera capture, local check-in queue, Clean Day Card.
- Demo/seed account and realistic history for a reliable presentation.

### Phase 2 — Personal depth

- Meal logging and IFCT-backed estimates.
- Workout logging by activity type and personal best detection.
- Progress calendar, optional body trends, recap, streak rules/freezes, rest/travel/sick mode.
- Buddy chat with a limited, dependable tool set and memory controls.
- Web photo upload/camera support and iOS Vision cutout; add the first AI style after Clean cards are polished.

### Phase 3 — Proactive buddy and crew

- Rule-based slip events, explainable private nudges, scheduled recap.
- Crew create/join by link and QR, board, check-ins, schedule overlap, opt-in roast.
- Challenges, pacts, crew streak, and Wrapped.
- Web realtime and iOS push/APNs; browser notifications are optional enhancement.

### Phase 4 — Community and native advantage

- Discover, host, request/approve, recommendations, and explicit check-in.
- Session report/block and visibility controls.
- HealthKit sync, widgets, pose-aligned reels, richer offline behavior, and native share sheet.
- Add remaining card styles and milestone templates.

### Phase 5 — Growth and monetization

- Pro plan and usage controls for AI cards, premium styles, extended chat, and HD reels.
- Clubs, recurring sessions, paid booking and service fee.
- Sponsored crew challenges.
- Analytics for acquisition, activation, week-four retention, workout consistency, return-after-gap, and social conversion—using privacy-conscious aggregated events.

## Definition of ready for a public beta

- A new user can sign up on web, create a plan, check in, and see a Day Card without installing the app.
- The same account can sign into iOS and see the same plan, check-ins, and crew state.
- A user can complete core flows without camera, notifications, HealthKit, or nutrition permissions.
- No cross-user access is possible for private plans, photos, meals, memory, or workout details under RLS.
- A user can recover from a missed session without losing access to their history or being publicly exposed.
- Crew visibility, roast, and sharing are explicit and adjustable.
- Buddy actions that edit or publish data require confirmation and are auditable.
- Web works on narrow phone screens and desktop; iOS has graceful offline and permission-denial states.
- Core operations have clear pending, success, and failure feedback; retries do not duplicate records.

## Product measures

Measure whether Showup helps people continue, not just whether they open the app:

- **Activation:** completed first plan and first check-in; time to first Day Card.
- **Consistency:** planned sessions completed per user-week and rescheduled sessions completed.
- **Recovery:** share of users who check in again within seven days after a missed planned session.
- **Social value:** invited crew activation, accepted train-together suggestions, and sessions attended after a match.
- **Trust:** notification mute rate, memory deletions, photo-cloud opt-in, and user-reported relevance of nudges.
- **Platform reach:** web signup-to-first-check-in and web-to-iOS continuation, measured without making the latter a success requirement.
- **Quality and cost:** AI calls per active user, card generation failure/latency, meal correction rate, sync errors, and support incidents.

Do not optimize only for streak length, calorie logging, or daily opens. A streak can motivate some people but a broken streak can also undermine future engagement; keep restart behavior visible and treat consistency over time as the outcome. [Research on broken streaks](https://app.cochat.ai/papers/10.1093/jcr/ucac029)

## Research notes informing this plan

- Activity app research supports self-monitoring, goal-setting, timely prompts, and social support as useful design ingredients, but engagement and long-term behavior are not identical outcomes. Showup should measure completed activity and successful returns, not just notifications opened.
- A study of activity-tracking networks found that new social connections were associated with increased in-app activity, retention, and physical activity. The design implication is to help users make meaningful training connections, not build a generic feed. [Study](https://arxiv.org/abs/1612.03053)
- Public commitment research has found that publicizing goals can suppress commitment-making for some users. Keep crew participation invitation-based and sharing granular and optional. [ACM study overview](https://www.youtube.com/watch?v=-XJ0yYhNuI8)
- Apple Vision supports person segmentation and body pose analysis; HealthKit is provided through Apple platform APIs. These are good reasons for an iOS app alongside web, rather than trying to force every device feature into browser parity. [Vision](https://developer.apple.com/documentation/Vision), [HealthKit](https://developer.apple.com/documentation/healthkit)
- Supabase has JavaScript and Swift clients, making a single backend practical for the two clients. Shared business rules and authorization remain server-side. [Client library list](https://supabase.com/docs/guides/api/rest/client-libs)

## Final recommendation

Build Showup as a **web-first-accessible, iOS-enhanced, shared-account product**. The web app earns the first try and supports the complete core loop. iOS deepens the photo ritual, HealthKit connection, widget, and offline/native experience. Both clients should share the same backend contract, privacy model, buddy rules, and product language.

The parallel design work is an input to Phase 0: preserve the designer’s visual direction, and align it to the shared interaction states and platform differences listed above. The product plan defines what must work; the design work can now determine how it should look and feel.
