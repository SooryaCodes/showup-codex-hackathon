# Showup Supabase integration

Target project: `slgpemmxqqpdrnubnwze` (`https://slgpemmxqqpdrnubnwze.supabase.co`).

The migrations `20261210191127_showup_core.sql` and `20261210192734_upsert_daily_checkin.sql` are applied to this new project. The previous `kit` project is not referenced. The schema has 16 public tables with RLS enabled; no test users or application rows have been added.

## Web API

- `web/lib/supabase/client.js`: `createSupabaseBrowserClient()` returns a browser client or `null` when configuration is absent or unsafe.
- `web/lib/supabase/server.js`: `createSupabaseServerClient()` creates a request-scoped cookie client or returns `null` when not configured.
- `web/lib/supabase/auth.js`: `getAuthenticatedUser()` uses `auth.getUser()` and returns a minimal verified identity.
- `web/lib/supabase/session.js` + `web/proxy.js`: refreshes cookie sessions with `auth.getClaims()` on Next.js 16 requests; it does not act as an authorization boundary.
- `web/app/actions/auth.js`: `signUp(formData)`, `signIn(formData)`, and `signOut()` are validated server actions. They return serializable `{ ok, code?, message?, user?, requiresEmailConfirmation? }` values.
- `web/lib/supabase/flow-persistence.js`: persists workout check-ins with the authenticated RPC and meal/item records through the RLS-protected Data API.

The web app already has `web/.env.local` pointing at this project. The example file contains only a placeholder public key. Only a Supabase publishable key belongs in `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`; service-role/secret keys are rejected by the client configuration helper.

## iOS API

`ShowupSupabaseService` lives at `ios/Showup/Services/ShowupSupabaseService.swift` and is compiled with every Swift file under `ios/Showup/`.

```swift
let client = try ShowupSupabaseService.client()
for await (event, session) in client.auth.authStateChanges {
    // Map event/session into app auth state.
}

let response = try await ShowupSupabaseService.signUp(email: email, password: password)
let session = try await ShowupSupabaseService.signIn(email: email, password: password)
try await ShowupSupabaseService.signOut()
```

`isConfigured` lets the UI render an offline/configuration state before invoking an auth call. Copy `ios/Showup/ShowupSecrets.xcconfig.example` to the ignored `ios/Showup/ShowupSecrets.xcconfig`, then set `SHOWUP_SUPABASE_PUBLISHABLE_KEY`. No privileged key is needed in the app.

## Database contract

- `profiles`, `check_ins`, `workout_sessions`, `session_entries`, `meals`, and `meal_items` are keyed to Auth users and protected by ownership RLS. Profile cards expose only `handle`, `display_name`, `avatar_url`, `bio`, and timestamps to signed-in users.
- `upsert_daily_checkin(p_check_in_date, p_check_in_type, p_mood, p_energy, p_note)` binds ownership to `auth.uid()` and upserts the unique user/date/type record without granting clients permission to change `user_id`.
- `crews`, `crew_members`, and `crew_invites` use crew membership/role checks. `join_crew(p_invite_code)` is the authenticated invite redemption RPC.
- `challenges` and `challenge_participants` support public, private, and crew challenges. Client writes can join a challenge; progress is service-owned.
- `battles`, `battle_participants`, and `battle_invites` support invite-only/crew lobbies. Creating a battle enrolls its owner and creates an invite; other users join with `join_battle(p_invite_code)`. Score fields are readable by authorized battle members but writable only by a trusted processor/service role.
- `buddy_memories` are private to the owner. `notifications` are written by trusted server code and readable/updatable/deletable by their recipient.
- Tables have explicit least-privilege grants as well as RLS. The migration does not grant `anon` access to user data; `anon` can only read active public challenges.

The migration is applied and was verified against the live project. Keep `public` in the project's Data API exposed schemas for the Supabase clients to reach the granted tables. Email/password sign-up and sign-in are wired in both clients. Email confirmation behavior, allowed redirect URLs, and any Apple/SMS provider settings are project-level Auth configuration and still need configuring before those paths can be enabled.

The migrations and RLS grants were verified against the live project. No test account or user data has been created. Email confirmation behavior, allowed redirect URLs, and Apple/SMS provider credentials still need project-level setup.

## Buddy Edge Function

`supabase/functions/buddy/index.ts` exposes `chat`, `meal_photo`, and `caption` actions (with `meal` and `captions` aliases for the original step 3 names). Chat reads only the signed-in user's recent check-ins and meals. Supabase verifies the user JWT before invoking the function, and the handler confirms the user with `auth.getUser()` before making RLS-scoped queries.

Set `OPENAI_API_KEY` as an Edge Function secret in the Supabase Dashboard under **Edge Functions → Secrets**. The key is never added to the web app or checked into this repository. JWT verification stays enabled.

This workspace does not have the Supabase CLI installed or a linked project. Once the CLI is installed and authenticated, deploy to the target project with:

```sh
supabase login
supabase link --project-ref slgpemmxqqpdrnubnwze
supabase functions deploy buddy --project-ref slgpemmxqqpdrnubnwze
```

The function URL is `https://slgpemmxqqpdrnubnwze.supabase.co/functions/v1/buddy`.
