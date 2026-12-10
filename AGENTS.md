# Showup — agent rules

Read TODAY.md for file ownership and today's feature list.

## Git (mandatory)
- Commit after every verified step. `git add <only the paths you own>` — never `git add -A` / `git add .`.
- Message format: `<area>: <what changed>` — areas: infra, supabase, design, web, reps, battle, buddy, daycard, journey, demo, crew, ios, docs.
- Author is the repo owner's git identity. Do not add Co-authored-by or any AI-assistant trailer other than Codex's own default.
- Never commit secrets: .env*, ios/Showup/ShowupSecrets.xcconfig, keys, tokens.
- Never rewrite history (no reset --hard, rebase, amend of pushed commits, force-push).
- If `index.lock` exists, wait a few seconds and retry — other chats commit too.
- Push after committing when a remote exists.
