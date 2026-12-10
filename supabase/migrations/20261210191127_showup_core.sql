-- Showup core schema for project slgpemmxqqpdrnubnwze.

-- New public objects must stay closed by default; later migrations should add
-- only the grants each API role needs.
alter default privileges for role postgres in schema public
  revoke select, insert, update, delete on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke execute on functions from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke usage, select on sequences from anon, authenticated;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  handle text,
  display_name text not null default 'Showup athlete',
  avatar_url text,
  bio text check (bio is null or char_length(bio) <= 280),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_handle_format check (
    handle is null or handle ~ '^[a-z0-9_]{3,24}$'
  )
);
create unique index profiles_handle_lower_unique on public.profiles (lower(handle)) where handle is not null;

create table public.check_ins (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  check_in_date date not null default current_date,
  check_in_type text not null check (check_in_type in ('morning', 'workout', 'nutrition', 'reflection')),
  mood smallint check (mood between 1 and 5),
  energy smallint check (energy between 1 and 5),
  note text check (note is null or char_length(note) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, check_in_date, check_in_type)
);
create index check_ins_user_date_idx on public.check_ins (user_id, check_in_date desc);

create table public.workout_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  crew_id uuid,
  activity text not null check (char_length(activity) between 1 and 100),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  duration_seconds integer check (duration_seconds is null or duration_seconds between 0 and 86400),
  claimed_reps integer not null default 0 check (claimed_reps >= 0),
  source text not null default 'manual' check (source in ('manual', 'camera', 'watch')),
  visibility text not null default 'private' check (visibility in ('private', 'crew')),
  verification_status text not null default 'unverified' check (verification_status in ('unverified', 'verified', 'rejected')),
  notes text check (notes is null or char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  check (ended_at is null or ended_at >= started_at)
);
create index workout_sessions_user_started_idx on public.workout_sessions (user_id, started_at desc);
create index workout_sessions_crew_started_idx on public.workout_sessions (crew_id, started_at desc) where crew_id is not null;

create table public.session_entries (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise text not null check (char_length(exercise) between 1 and 100),
  set_number smallint check (set_number is null or set_number > 0),
  reps integer check (reps is null or reps >= 0),
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  weight_kg numeric(7, 2) check (weight_kg is null or weight_kg >= 0),
  created_at timestamptz not null default now(),
  foreign key (session_id, user_id) references public.workout_sessions (id, user_id) on delete cascade
);
create index session_entries_session_idx on public.session_entries (session_id, created_at);

create table public.crews (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  slug text not null check (slug ~ '^[a-z0-9][a-z0-9-]{1,47}$'),
  description text check (description is null or char_length(description) <= 500),
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index crews_slug_lower_unique on public.crews (lower(slug));
alter table public.workout_sessions
  add constraint workout_sessions_crew_fk foreign key (crew_id) references public.crews (id) on delete set null;

create table public.crew_members (
  id uuid primary key default gen_random_uuid(),
  crew_id uuid not null references public.crews (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  joined_at timestamptz not null default now(),
  unique (crew_id, user_id)
);
create index crew_members_user_crew_idx on public.crew_members (user_id, crew_id);
create unique index crew_members_one_owner_idx on public.crew_members (crew_id) where role = 'owner';

create table public.crew_invites (
  id uuid primary key default gen_random_uuid(),
  crew_id uuid not null references public.crews (id) on delete cascade,
  created_by uuid not null references auth.users (id) on delete cascade,
  code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  expires_at timestamptz not null default (now() + interval '7 days'),
  max_uses integer not null default 25 check (max_uses between 1 and 1000),
  uses_count integer not null default 0 check (uses_count >= 0),
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);
create index crew_invites_crew_idx on public.crew_invites (crew_id, created_at desc);

create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users (id) on delete cascade,
  crew_id uuid references public.crews (id) on delete set null,
  title text not null check (char_length(title) between 1 and 120),
  description text check (description is null or char_length(description) <= 2000),
  challenge_type text not null check (challenge_type in ('reps', 'streak', 'distance', 'duration', 'nutrition', 'custom')),
  metric text not null check (char_length(metric) between 1 and 40),
  target_value numeric(12, 2) not null check (target_value > 0),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  visibility text not null default 'crew' check (visibility in ('private', 'crew', 'public')),
  status text not null default 'active' check (status in ('draft', 'active', 'completed', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index challenges_crew_time_idx on public.challenges (crew_id, starts_at, ends_at) where crew_id is not null;
create index challenges_public_active_idx on public.challenges (ends_at) where visibility = 'public' and status = 'active';

create table public.challenge_participants (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.challenges (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  progress_value numeric(12, 2) not null default 0 check (progress_value >= 0),
  joined_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (challenge_id, user_id)
);
create index challenge_participants_user_idx on public.challenge_participants (user_id, challenge_id);

create table public.battles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  crew_id uuid references public.crews (id) on delete set null,
  challenge_id uuid references public.challenges (id) on delete set null,
  exercise text not null check (char_length(exercise) between 1 and 100),
  duration_seconds integer not null default 60 check (duration_seconds between 10 and 3600),
  max_players smallint not null default 8 check (max_players between 2 and 8),
  visibility text not null default 'invite' check (visibility in ('invite', 'crew')),
  status text not null default 'lobby' check (status in ('lobby', 'countdown', 'live', 'completed', 'cancelled')),
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at >= starts_at)
);
create index battles_owner_created_idx on public.battles (owner_id, created_at desc);
create index battles_crew_status_idx on public.battles (crew_id, status, created_at desc) where crew_id is not null;

create table public.battle_participants (
  id uuid primary key default gen_random_uuid(),
  battle_id uuid not null references public.battles (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  status text not null default 'joined' check (status in ('joined', 'ready', 'playing', 'finished', 'left')),
  reps integer not null default 0 check (reps >= 0),
  form_score numeric(5, 2) check (form_score is null or form_score between 0 and 100),
  placement smallint check (placement is null or placement > 0),
  joined_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (battle_id, user_id)
);
create index battle_participants_user_idx on public.battle_participants (user_id, battle_id);

create table public.battle_invites (
  id uuid primary key default gen_random_uuid(),
  battle_id uuid not null references public.battles (id) on delete cascade,
  created_by uuid not null references auth.users (id) on delete cascade,
  code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  expires_at timestamptz not null default (now() + interval '1 day'),
  max_uses integer not null default 8 check (max_uses between 1 and 8),
  uses_count integer not null default 0 check (uses_count >= 0),
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);
create index battle_invites_battle_idx on public.battle_invites (battle_id, created_at desc);

create table public.meals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  meal_type text not null check (meal_type in ('breakfast', 'lunch', 'dinner', 'snack', 'other')),
  eaten_at timestamptz not null default now(),
  photo_path text,
  notes text check (notes is null or char_length(notes) <= 2000),
  source text not null default 'manual' check (source in ('manual', 'photo', 'imported')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);
create index meals_user_eaten_idx on public.meals (user_id, eaten_at desc);

create table public.meal_items (
  id uuid primary key default gen_random_uuid(),
  meal_id uuid not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  quantity numeric(10, 2) not null default 1 check (quantity > 0),
  unit text not null default 'serving' check (char_length(unit) between 1 and 32),
  calories numeric(10, 2) check (calories is null or calories >= 0),
  protein_g numeric(10, 2) check (protein_g is null or protein_g >= 0),
  carbs_g numeric(10, 2) check (carbs_g is null or carbs_g >= 0),
  fat_g numeric(10, 2) check (fat_g is null or fat_g >= 0),
  fiber_g numeric(10, 2) check (fiber_g is null or fiber_g >= 0),
  created_at timestamptz not null default now(),
  foreign key (meal_id, user_id) references public.meals (id, user_id) on delete cascade
);
create index meal_items_meal_idx on public.meal_items (meal_id, created_at);

create table public.buddy_memories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  category text not null check (category in ('preference', 'goal', 'barrier', 'schedule', 'milestone', 'other')),
  memory text not null check (char_length(memory) between 1 and 2000),
  source text not null default 'conversation' check (source in ('conversation', 'user_edit', 'activity')),
  importance smallint not null default 3 check (importance between 1 and 5),
  last_used_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index buddy_memories_user_idx on public.buddy_memories (user_id, importance desc, updated_at desc);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  category text not null check (category in ('battle', 'crew', 'challenge', 'buddy', 'system')),
  title text not null check (char_length(title) between 1 and 160),
  body text check (body is null or char_length(body) <= 1000),
  payload jsonb not null default '{}'::jsonb check (jsonb_typeof(payload) = 'object'),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_unread_idx on public.notifications (user_id, created_at desc) where read_at is null;

create or replace function private.is_crew_member(p_crew_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.crew_members cm
    where cm.crew_id = p_crew_id and cm.user_id = (select auth.uid())
  );
$$;

create or replace function private.has_crew_role(p_crew_id uuid, p_roles text[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.crew_members cm
    where cm.crew_id = p_crew_id
      and cm.user_id = (select auth.uid())
      and cm.role = any (p_roles)
  );
$$;

create or replace function private.is_battle_participant(p_battle_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.battle_participants bp
    where bp.battle_id = p_battle_id and bp.user_id = (select auth.uid())
  );
$$;

create or replace function private.is_battle_owner(p_battle_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.battles b
    where b.id = p_battle_id and b.owner_id = (select auth.uid())
  );
$$;

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(pg_catalog.btrim(new.raw_user_meta_data ->> 'display_name'), ''), 'Showup athlete')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create or replace function private.add_crew_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.crew_members (crew_id, user_id, role)
  values (new.id, new.owner_id, 'owner');
  return new;
end;
$$;

create or replace function private.create_default_battle_invite()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.battle_participants (battle_id, user_id, status)
  values (new.id, new.owner_id, 'joined');

  insert into public.battle_invites (battle_id, created_by, max_uses)
  values (new.id, new.owner_id, new.max_players);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

create trigger crews_add_owner
  after insert on public.crews
  for each row execute function private.add_crew_owner();

create trigger battles_add_invite
  after insert on public.battles
  for each row execute function private.create_default_battle_invite();

create trigger profiles_set_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger check_ins_set_updated_at before update on public.check_ins
  for each row execute function private.set_updated_at();
create trigger workout_sessions_set_updated_at before update on public.workout_sessions
  for each row execute function private.set_updated_at();
create trigger crews_set_updated_at before update on public.crews
  for each row execute function private.set_updated_at();
create trigger challenges_set_updated_at before update on public.challenges
  for each row execute function private.set_updated_at();
create trigger battles_set_updated_at before update on public.battles
  for each row execute function private.set_updated_at();
create trigger meals_set_updated_at before update on public.meals
  for each row execute function private.set_updated_at();
create trigger buddy_memories_set_updated_at before update on public.buddy_memories
  for each row execute function private.set_updated_at();

-- Invite redemption is the only client path that can create a crew/battle membership.
-- Codes are checked and consumed while both the invite and target row are locked.
create or replace function public.join_crew(p_invite_code text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_invite public.crew_invites%rowtype;
  v_member_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_invite
  from public.crew_invites ci
  where ci.code = pg_catalog.upper(pg_catalog.btrim(p_invite_code))
  for update;

  if not found or v_invite.revoked_at is not null or v_invite.expires_at <= pg_catalog.now()
     or v_invite.uses_count >= v_invite.max_uses then
    raise exception 'Invalid or unavailable crew invite' using errcode = '22023';
  end if;

  insert into public.crew_members (crew_id, user_id, role)
  values (v_invite.crew_id, v_uid, 'member')
  on conflict (crew_id, user_id) do nothing
  returning id into v_member_id;

  if v_member_id is null then
    select cm.id into v_member_id from public.crew_members cm
    where cm.crew_id = v_invite.crew_id and cm.user_id = v_uid;
  else
    update public.crew_invites set uses_count = uses_count + 1 where id = v_invite.id;
  end if;

  return v_invite.crew_id;
end;
$$;

create or replace function public.join_battle(p_invite_code text)
returns table (battle_id uuid, participant_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_invite public.battle_invites%rowtype;
  v_battle public.battles%rowtype;
  v_participant_id uuid;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select bi.* into v_invite
  from public.battle_invites bi
  where bi.code = pg_catalog.upper(pg_catalog.btrim(p_invite_code))
  for update;

  if not found or v_invite.revoked_at is not null or v_invite.expires_at <= pg_catalog.now()
     or v_invite.uses_count >= v_invite.max_uses then
    raise exception 'Invalid or unavailable battle invite' using errcode = '22023';
  end if;

  select b.* into v_battle from public.battles b
  where b.id = v_invite.battle_id
  for update;

  if not found or v_battle.status <> 'lobby' then
    raise exception 'Invalid or unavailable battle invite' using errcode = '22023';
  end if;

  select bp.id into v_participant_id from public.battle_participants bp
  where bp.battle_id = v_battle.id and bp.user_id = v_uid;

  if v_participant_id is not null then
    return query select v_battle.id, v_participant_id;
    return;
  end if;

  select pg_catalog.count(*)::integer into v_count from public.battle_participants bp
  where bp.battle_id = v_battle.id and bp.status <> 'left';

  if v_count >= v_battle.max_players then
    raise exception 'Battle is full' using errcode = '22023';
  end if;

  insert into public.battle_participants (battle_id, user_id)
  values (v_battle.id, v_uid)
  returning id into v_participant_id;

  update public.battle_invites set uses_count = uses_count + 1 where id = v_invite.id;
  return query select v_battle.id, v_participant_id;
end;
$$;

-- Enable RLS on every table in the exposed public schema.
alter table public.profiles enable row level security;
alter table public.check_ins enable row level security;
alter table public.workout_sessions enable row level security;
alter table public.session_entries enable row level security;
alter table public.crews enable row level security;
alter table public.crew_members enable row level security;
alter table public.crew_invites enable row level security;
alter table public.challenges enable row level security;
alter table public.challenge_participants enable row level security;
alter table public.battles enable row level security;
alter table public.battle_participants enable row level security;
alter table public.battle_invites enable row level security;
alter table public.meals enable row level security;
alter table public.meal_items enable row level security;
alter table public.buddy_memories enable row level security;
alter table public.notifications enable row level security;

create policy "Authenticated users can view public profile cards"
  on public.profiles for select to authenticated using (true);
create policy "Users update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "Users manage their own check-ins"
  on public.check_ins for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "Users view their sessions and shared crew sessions"
  on public.workout_sessions for select to authenticated using (
    user_id = (select auth.uid())
    or (visibility = 'crew' and crew_id is not null and (select private.is_crew_member(crew_id)))
  );
create policy "Users create their own sessions"
  on public.workout_sessions for insert to authenticated with check (
    user_id = (select auth.uid())
    and (crew_id is null or (select private.is_crew_member(crew_id)))
  );
create policy "Users update their own sessions"
  on public.workout_sessions for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and (crew_id is null or (select private.is_crew_member(crew_id))));
create policy "Users delete their own sessions"
  on public.workout_sessions for delete to authenticated using (user_id = (select auth.uid()));

create policy "Users view their session entries and shared crew entries"
  on public.session_entries for select to authenticated using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.workout_sessions ws
      where ws.id = session_entries.session_id and ws.user_id = session_entries.user_id
        and ws.visibility = 'crew' and ws.crew_id is not null
        and (select private.is_crew_member(ws.crew_id))
    )
  );
create policy "Users add entries to their own sessions"
  on public.session_entries for insert to authenticated with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.workout_sessions ws where ws.id = session_id and ws.user_id = (select auth.uid()))
  );
create policy "Users remove their session entries"
  on public.session_entries for delete to authenticated using (user_id = (select auth.uid()));

create policy "Crew members can see their crews"
  on public.crews for select to authenticated using (
    owner_id = (select auth.uid()) or (select private.is_crew_member(id))
  );
create policy "Users create crews they own"
  on public.crews for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "Crew owners update their crews"
  on public.crews for update to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy "Crew owners delete their crews"
  on public.crews for delete to authenticated using (owner_id = (select auth.uid()));

create policy "Crew members can view membership"
  on public.crew_members for select to authenticated using ((select private.is_crew_member(crew_id)));
create policy "Crew owners and admins add members"
  on public.crew_members for insert to authenticated with check (
    (select private.has_crew_role(crew_id, array['owner', 'admin']))
  );
create policy "Owners and admins update member roles"
  on public.crew_members for update to authenticated
  using (
    (select private.has_crew_role(crew_id, array['owner']))
    or ((select private.has_crew_role(crew_id, array['admin'])) and role <> 'owner')
  )
  with check (
    ((select private.has_crew_role(crew_id, array['owner'])) and (user_id <> (select auth.uid()) or role = 'owner'))
    or ((select private.has_crew_role(crew_id, array['admin'])) and role in ('admin', 'member'))
  );
create policy "Members leave and managers remove members"
  on public.crew_members for delete to authenticated using (
    (user_id = (select auth.uid()) and role <> 'owner')
    or ((select private.has_crew_role(crew_id, array['owner'])) and user_id <> (select auth.uid()))
    or ((select private.has_crew_role(crew_id, array['admin'])) and role <> 'owner')
  );

create policy "Crew managers view crew invites"
  on public.crew_invites for select to authenticated using (
    (created_by = (select auth.uid()))
    or (select private.has_crew_role(crew_id, array['owner', 'admin']))
  );
create policy "Crew managers create invites"
  on public.crew_invites for insert to authenticated with check (
    created_by = (select auth.uid())
    and (select private.has_crew_role(crew_id, array['owner', 'admin']))
  );
create policy "Crew managers update invites"
  on public.crew_invites for update to authenticated
  using ((select private.has_crew_role(crew_id, array['owner', 'admin'])))
  with check ((select private.has_crew_role(crew_id, array['owner', 'admin'])));
create policy "Crew managers delete invites"
  on public.crew_invites for delete to authenticated using (
    (select private.has_crew_role(crew_id, array['owner', 'admin']))
  );

create policy "Anyone can discover active public challenges"
  on public.challenges for select to anon using (visibility = 'public' and status = 'active');
create policy "Signed-in users can view public, owned, and crew challenges"
  on public.challenges for select to authenticated using (
    (visibility = 'public' and status = 'active')
    or created_by = (select auth.uid())
    or (crew_id is not null and (select private.is_crew_member(crew_id)))
  );
create policy "Users create challenges for themselves or their crews"
  on public.challenges for insert to authenticated with check (
    created_by = (select auth.uid())
    and (crew_id is null or (select private.is_crew_member(crew_id)))
  );
create policy "Challenge creators update their challenges"
  on public.challenges for update to authenticated
  using (created_by = (select auth.uid()))
  with check (created_by = (select auth.uid()) and (crew_id is null or (select private.is_crew_member(crew_id))));
create policy "Challenge creators delete their challenges"
  on public.challenges for delete to authenticated using (created_by = (select auth.uid()));

create policy "Participants see their own and shared challenge participants"
  on public.challenge_participants for select to authenticated using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.challenges c
      where c.id = challenge_id and (
        c.created_by = (select auth.uid())
        or (c.visibility = 'public' and c.status = 'active')
        or (c.crew_id is not null and (select private.is_crew_member(c.crew_id)))
      )
    )
  );
create policy "Users join visible active challenges"
  on public.challenge_participants for insert to authenticated with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.challenges c
      where c.id = challenge_id and c.status = 'active'
        and c.ends_at > now()
        and (
          (c.visibility = 'public' and c.status = 'active')
          or c.created_by = (select auth.uid())
          or (c.crew_id is not null and (select private.is_crew_member(c.crew_id)))
        )
    )
  );
create policy "Users leave their challenges"
  on public.challenge_participants for delete to authenticated using (user_id = (select auth.uid()));

create policy "Battle owners, participants, and crew members view battles"
  on public.battles for select to authenticated using (
    owner_id = (select auth.uid())
    or (select private.is_battle_participant(id))
    or (crew_id is not null and (select private.is_crew_member(crew_id)))
  );
create policy "Users create battles they own"
  on public.battles for insert to authenticated with check (
    owner_id = (select auth.uid())
    and (crew_id is null or (select private.is_crew_member(crew_id)))
  );
create policy "Battle owners update their battles"
  on public.battles for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()) and (crew_id is null or (select private.is_crew_member(crew_id))));
create policy "Battle owners delete their battles"
  on public.battles for delete to authenticated using (owner_id = (select auth.uid()));

create policy "Battle participants see the lobby roster"
  on public.battle_participants for select to authenticated using (
    user_id = (select auth.uid())
    or (select private.is_battle_owner(battle_id))
    or (select private.is_battle_participant(battle_id))
    or exists (
      select 1 from public.battles b
      where b.id = battle_id and b.crew_id is not null
        and (select private.is_crew_member(b.crew_id))
    )
  );

create policy "Battle owners and crew admins view battle invites"
  on public.battle_invites for select to authenticated using (
    created_by = (select auth.uid())
    or (select private.is_battle_owner(battle_id))
    or exists (
      select 1 from public.battles b
      where b.id = battle_id and b.crew_id is not null
        and (select private.has_crew_role(b.crew_id, array['owner', 'admin']))
    )
  );
create policy "Battle managers create invites"
  on public.battle_invites for insert to authenticated with check (
    created_by = (select auth.uid())
    and (
      (select private.is_battle_owner(battle_id))
      or exists (
        select 1 from public.battles b
        where b.id = battle_id and b.crew_id is not null
          and (select private.has_crew_role(b.crew_id, array['owner', 'admin']))
      )
    )
  );
create policy "Battle managers update invites"
  on public.battle_invites for update to authenticated
  using (
    (select private.is_battle_owner(battle_id))
    or exists (
      select 1 from public.battles b
      where b.id = battle_id and b.crew_id is not null
        and (select private.has_crew_role(b.crew_id, array['owner', 'admin']))
    )
  )
  with check (
    (select private.is_battle_owner(battle_id))
    or exists (
      select 1 from public.battles b
      where b.id = battle_id and b.crew_id is not null
        and (select private.has_crew_role(b.crew_id, array['owner', 'admin']))
    )
  );
create policy "Battle managers delete invites"
  on public.battle_invites for delete to authenticated using (
    (select private.is_battle_owner(battle_id))
    or exists (
      select 1 from public.battles b
      where b.id = battle_id and b.crew_id is not null
        and (select private.has_crew_role(b.crew_id, array['owner', 'admin']))
    )
  );

create policy "Users manage their own meals"
  on public.meals for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "Users manage items on their own meals"
  on public.meal_items for all to authenticated
  using (user_id = (select auth.uid())) with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.meals m where m.id = meal_id and m.user_id = (select auth.uid()))
  );

create policy "Buddy memories are private to their owner"
  on public.buddy_memories for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "Users read their own notifications"
  on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy "Users mark their own notifications read"
  on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "Users delete their own notifications"
  on public.notifications for delete to authenticated using (user_id = (select auth.uid()));

-- Data API exposure and SQL grants are both explicit. RLS remains the row-level gate.
revoke all on schema public from public, anon, authenticated;
grant usage on schema public to anon, authenticated, service_role;
revoke all on all tables in schema public from public, anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

grant select, update (handle, display_name, avatar_url, bio) on public.profiles to authenticated;
grant select, insert, update (check_in_date, check_in_type, mood, energy, note), delete
  on public.check_ins to authenticated;

grant select, delete on public.workout_sessions to authenticated;
grant insert (user_id, crew_id, activity, started_at, ended_at, duration_seconds, claimed_reps, source, visibility, notes)
  on public.workout_sessions to authenticated;
grant update (ended_at, visibility, notes) on public.workout_sessions to authenticated;
grant select, delete on public.session_entries to authenticated;
grant insert (session_id, user_id, exercise, set_number, reps, duration_seconds, weight_kg)
  on public.session_entries to authenticated;

grant select, delete on public.crews to authenticated;
grant insert (owner_id, name, slug, description, avatar_url) on public.crews to authenticated;
grant update (name, slug, description, avatar_url) on public.crews to authenticated;
grant select, insert (crew_id, user_id, role), update (role), delete on public.crew_members to authenticated;
grant select, delete on public.crew_invites to authenticated;
grant insert (crew_id, created_by, expires_at, max_uses) on public.crew_invites to authenticated;
grant update (expires_at, max_uses, revoked_at) on public.crew_invites to authenticated;

grant select on public.challenges to anon;
grant select, delete on public.challenges to authenticated;
grant insert (created_by, crew_id, title, description, challenge_type, metric, target_value, starts_at, ends_at, visibility, status)
  on public.challenges to authenticated;
grant update (crew_id, title, description, challenge_type, metric, target_value, starts_at, ends_at, visibility, status)
  on public.challenges to authenticated;
grant select, delete on public.challenge_participants to authenticated;
grant insert (challenge_id, user_id) on public.challenge_participants to authenticated;

grant select (id, owner_id, crew_id, challenge_id, exercise, duration_seconds, max_players, visibility, status, starts_at, ends_at, created_at, updated_at)
  on public.battles to authenticated;
grant insert (owner_id, crew_id, challenge_id, exercise, duration_seconds, max_players, visibility, status, starts_at, ends_at)
  on public.battles to authenticated;
grant update (status, starts_at, ends_at) on public.battles to authenticated;
grant delete on public.battles to authenticated;
grant select on public.battle_participants to authenticated;
grant select, delete on public.battle_invites to authenticated;
grant insert (battle_id, created_by, expires_at, max_uses) on public.battle_invites to authenticated;
grant update (expires_at, max_uses, revoked_at) on public.battle_invites to authenticated;

grant select, delete on public.meals to authenticated;
grant insert (user_id, meal_type, eaten_at, photo_path, notes, source) on public.meals to authenticated;
grant update (meal_type, eaten_at, photo_path, notes, source) on public.meals to authenticated;
grant select, delete on public.meal_items to authenticated;
grant insert (meal_id, user_id, name, quantity, unit, calories, protein_g, carbs_g, fat_g, fiber_g)
  on public.meal_items to authenticated;
grant update (name, quantity, unit, calories, protein_g, carbs_g, fat_g, fiber_g) on public.meal_items to authenticated;

grant select, delete on public.buddy_memories to authenticated;
grant insert (user_id, category, memory, source, importance, last_used_at) on public.buddy_memories to authenticated;
grant update (category, memory, source, importance, last_used_at) on public.buddy_memories to authenticated;
grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

grant execute on function private.is_crew_member(uuid) to authenticated;
grant execute on function private.has_crew_role(uuid, text[]) to authenticated;
grant execute on function private.is_battle_participant(uuid) to authenticated;
grant execute on function private.is_battle_owner(uuid) to authenticated;

revoke all on function private.set_updated_at() from public, anon, authenticated;
revoke all on function private.handle_new_user() from public, anon, authenticated;
revoke all on function private.add_crew_owner() from public, anon, authenticated;
revoke all on function private.create_default_battle_invite() from public, anon, authenticated;
revoke all on function public.join_crew(text) from public, anon;
revoke all on function public.join_battle(text) from public, anon;
grant execute on function public.join_crew(text) to authenticated;
grant execute on function public.join_battle(text) to authenticated;

-- Scores and challenge progress are intentionally server-owned. The native/web clients
-- can join and read lobbies, but only a trusted processor/service role may record them.
grant all privileges on all tables in schema public to service_role;
