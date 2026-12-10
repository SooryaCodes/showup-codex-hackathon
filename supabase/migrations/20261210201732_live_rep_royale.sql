-- Live Rep Royale: guest display names, idempotent rep events, synced rounds.

create or replace function private.generate_battle_join_code()
returns text
language sql
volatile
set search_path = ''
as $$
  select pg_catalog.string_agg(
    pg_catalog.substr('ABCDEFGHJKLMNPQRSTUVWXYZ', pg_catalog.floor(pg_catalog.random() * 24)::integer + 1, 1),
    '' order by letters.position
  )
  from pg_catalog.generate_series(1, 4) as letters(position);
$$;

alter table public.battle_invites
  alter column code set default private.generate_battle_join_code();

create or replace function private.create_default_battle_invite()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code text;
begin
  insert into public.battle_participants (battle_id, user_id, status)
  values (new.id, new.owner_id, 'joined');

  loop
    v_code := private.generate_battle_join_code();
    begin
      insert into public.battle_invites (battle_id, created_by, max_uses, code)
      values (new.id, new.owner_id, new.max_players, v_code);
      exit;
    exception when unique_violation then
      null;
    end;
  end loop;

  return new;
end;
$$;

alter table public.battles alter column owner_id drop not null;
alter table public.battle_participants alter column user_id drop not null;
alter table public.battle_invites alter column created_by drop not null;
alter table public.battles add column owner_player_id uuid;

create table public.battle_players (
  id uuid primary key default gen_random_uuid(),
  battle_id uuid not null references public.battles (id) on delete cascade,
  participant_id uuid unique references public.battle_participants (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,
  guest_token_hash text,
  is_host boolean not null default false,
  display_name text not null check (char_length(display_name) between 1 and 32),
  reps integer not null default 0 check (reps >= 0),
  form_score numeric(5, 2) check (form_score is null or form_score between 0 and 100),
  joined_at timestamptz not null default now(),
  unique (battle_id, user_id),
  unique (battle_id, guest_token_hash),
  check (
    (user_id is not null and guest_token_hash is null)
    or (user_id is null and guest_token_hash is not null)
  )
);
alter table public.battles
  add constraint battles_owner_player_id_fkey
  foreign key (owner_player_id) references public.battle_players (id) on delete set null;
create index battle_players_battle_rank_idx
  on public.battle_players (battle_id, reps desc, joined_at asc);

create table public.battle_reps (
  id uuid primary key default gen_random_uuid(),
  battle_id uuid not null references public.battles (id) on delete cascade,
  player_id uuid not null references public.battle_players (id) on delete cascade,
  event_id uuid not null,
  recorded_at timestamptz not null default clock_timestamp(),
  unique (player_id, event_id)
);
create index battle_reps_battle_player_time_idx
  on public.battle_reps (battle_id, player_id, recorded_at);

alter table public.battle_players enable row level security;
alter table public.battle_reps enable row level security;

create policy "Battle players read their battle roster"
  on public.battle_players for select to authenticated using (
    (select private.is_battle_participant(battle_id))
  );

grant select on public.battle_players to authenticated;
grant all privileges on public.battle_players, public.battle_reps to service_role;

create or replace function public.create_royale_battle(
  p_exercise text,
  p_display_name text,
  p_duration_seconds integer default 60
)
returns table (battle_id uuid, join_code text, participant_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_battle_id uuid;
  v_participant_id uuid;
  v_player_id uuid;
  v_code text;
  v_name text := pg_catalog.btrim(p_display_name);
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_exercise is null or pg_catalog.char_length(pg_catalog.btrim(p_exercise)) not between 1 and 100 then
    raise exception 'Choose an exercise' using errcode = '22023';
  end if;
  if v_name is null or pg_catalog.char_length(v_name) not between 1 and 32 then
    raise exception 'Name must be 1 to 32 characters' using errcode = '22023';
  end if;
  if p_duration_seconds not between 10 and 3600 then
    raise exception 'Battle duration must be between 10 and 3600 seconds' using errcode = '22023';
  end if;

  insert into public.battles (owner_id, exercise, duration_seconds, max_players, visibility)
  values (v_uid, pg_catalog.btrim(p_exercise), p_duration_seconds, 8, 'invite')
  returning id into v_battle_id;

  select bp.id into v_participant_id
  from public.battle_participants bp
  where bp.battle_id = v_battle_id and bp.user_id = v_uid;

  select bi.code into v_code
  from public.battle_invites bi
  where bi.battle_id = v_battle_id and bi.revoked_at is null
  order by bi.created_at desc
  limit 1;

  insert into public.battle_players (battle_id, participant_id, user_id, is_host, display_name)
  values (v_battle_id, v_participant_id, v_uid, true, v_name)
  returning id into v_player_id;

  update public.battles set owner_player_id = v_player_id where id = v_battle_id;

  return query select v_battle_id, v_code, v_participant_id;
end;
$$;

create or replace function public.register_battle_player(p_battle_id uuid, p_display_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_participant_id uuid;
  v_player_id uuid;
  v_name text := pg_catalog.btrim(p_display_name);
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if v_name is null or pg_catalog.char_length(v_name) not between 1 and 32 then
    raise exception 'Name must be 1 to 32 characters' using errcode = '22023';
  end if;

  select bp.id into v_participant_id
  from public.battle_participants bp
  join public.battles b on b.id = bp.battle_id
  where bp.battle_id = p_battle_id
    and bp.user_id = v_uid
    and bp.status <> 'left'
    and b.status = 'lobby';

  if v_participant_id is null then
    raise exception 'Join an open lobby before registering' using errcode = '42501';
  end if;

  insert into public.battle_players (battle_id, participant_id, user_id, display_name)
  values (p_battle_id, v_participant_id, v_uid, v_name)
  on conflict (battle_id, user_id) do update
    set display_name = excluded.display_name
  returning id into v_player_id;

  return v_player_id;
end;
$$;

create or replace function public.create_royale_guest_battle(
  p_exercise text,
  p_display_name text,
  p_duration_seconds integer,
  p_guest_token text
)
returns table (battle_id uuid, join_code text, player_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_battle_id uuid;
  v_participant_id uuid;
  v_player_id uuid;
  v_code text;
  v_name text := pg_catalog.btrim(p_display_name);
begin
  if p_guest_token is null or pg_catalog.char_length(p_guest_token) < 32 then
    raise exception 'Guest token is invalid' using errcode = '22023';
  end if;
  if p_exercise is null or pg_catalog.char_length(pg_catalog.btrim(p_exercise)) not between 1 and 100 then
    raise exception 'Choose an exercise' using errcode = '22023';
  end if;
  if v_name is null or pg_catalog.char_length(v_name) not between 1 and 32 then
    raise exception 'Name must be 1 to 32 characters' using errcode = '22023';
  end if;
  if p_duration_seconds not between 10 and 3600 then
    raise exception 'Battle duration must be between 10 and 3600 seconds' using errcode = '22023';
  end if;

  insert into public.battles (owner_id, exercise, duration_seconds, max_players, visibility)
  values (null, pg_catalog.btrim(p_exercise), p_duration_seconds, 8, 'invite')
  returning id into v_battle_id;

  select bp.id into v_participant_id
  from public.battle_participants bp
  where bp.battle_id = v_battle_id and bp.user_id is null
  order by bp.joined_at asc
  limit 1;

  select bi.code into v_code
  from public.battle_invites bi
  where bi.battle_id = v_battle_id and bi.revoked_at is null
  order by bi.created_at desc
  limit 1;

  insert into public.battle_players (battle_id, participant_id, guest_token_hash, is_host, display_name)
  values (v_battle_id, v_participant_id, pg_catalog.md5(p_guest_token), true, v_name)
  returning id into v_player_id;

  update public.battles set owner_player_id = v_player_id where id = v_battle_id;
  return query select v_battle_id, v_code, v_player_id;
end;
$$;

create or replace function public.join_royale_battle(
  p_code text,
  p_display_name text,
  p_guest_token text
)
returns table (battle_id uuid, player_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invite public.battle_invites%rowtype;
  v_battle public.battles%rowtype;
  v_player_id uuid;
  v_participant_id uuid;
  v_name text := pg_catalog.btrim(p_display_name);
  v_guest_hash text := pg_catalog.md5(p_guest_token);
  v_count integer;
begin
  if p_guest_token is null or pg_catalog.char_length(p_guest_token) < 32 then
    raise exception 'Guest token is invalid' using errcode = '22023';
  end if;
  if v_name is null or pg_catalog.char_length(v_name) not between 1 and 32 then
    raise exception 'Name must be 1 to 32 characters' using errcode = '22023';
  end if;

  select bi.* into v_invite
  from public.battle_invites bi
  where bi.code = pg_catalog.upper(pg_catalog.btrim(p_code))
    and bi.revoked_at is null
    and bi.expires_at > clock_timestamp()
  for update;

  if not found then
    raise exception 'Invalid or unavailable battle invite' using errcode = '22023';
  end if;

  select b.* into v_battle
  from public.battles b
  where b.id = v_invite.battle_id
  for update;
  if not found then
    raise exception 'Invalid or unavailable battle invite' using errcode = '22023';
  end if;

  select p.id into v_player_id
  from public.battle_players p
  where p.battle_id = v_battle.id and p.guest_token_hash = v_guest_hash;
  if v_player_id is not null then
    return query select v_battle.id, v_player_id;
    return;
  end if;

  if v_battle.status <> 'lobby' or v_invite.uses_count >= v_invite.max_uses then
    raise exception 'Invalid or unavailable battle invite' using errcode = '22023';
  end if;

  select pg_catalog.count(*)::integer into v_count
  from public.battle_players p
  where p.battle_id = v_battle.id;
  if v_count >= v_battle.max_players then
    raise exception 'Battle is full' using errcode = '22023';
  end if;

  insert into public.battle_participants (battle_id, user_id, status)
  values (v_battle.id, null, 'joined')
  returning id into v_participant_id;

  insert into public.battle_players (battle_id, participant_id, guest_token_hash, display_name)
  values (v_battle.id, v_participant_id, v_guest_hash, v_name)
  returning id into v_player_id;

  update public.battle_invites set uses_count = uses_count + 1 where id = v_invite.id;
  return query select v_battle.id, v_player_id;
end;
$$;

create or replace function public.set_battle_exercise(p_battle_id uuid, p_exercise text, p_guest_token text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if p_exercise is null or pg_catalog.char_length(pg_catalog.btrim(p_exercise)) not between 1 and 100 then
    raise exception 'Choose an exercise' using errcode = '22023';
  end if;

  update public.battles
  set exercise = pg_catalog.btrim(p_exercise)
  where id = p_battle_id
    and (
      owner_id = v_uid
      or owner_player_id in (
        select p.id from public.battle_players p
        where p.battle_id = p_battle_id
          and p.guest_token_hash = pg_catalog.md5(coalesce(p_guest_token, ''))
      )
    )
    and status = 'lobby';

  return found;
end;
$$;

create or replace function public.start_battle(p_battle_id uuid, p_guest_token text)
returns table (battle_id uuid, starts_at timestamptz, ends_at timestamptz, server_now timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_battle public.battles%rowtype;
  v_player_id uuid;
  v_now timestamptz := clock_timestamp();
  v_starts_at timestamptz;
  v_ends_at timestamptz;
begin
  select b.* into v_battle
  from public.battles b
  where b.id = p_battle_id
  for update;

  if found and v_uid is not null and v_battle.owner_id = v_uid then
    v_player_id := v_battle.owner_player_id;
  elsif found and p_guest_token is not null then
    select p.id into v_player_id
    from public.battle_players p
    where p.battle_id = p_battle_id
      and p.guest_token_hash = pg_catalog.md5(p_guest_token)
      and p.is_host;
  end if;

  if v_battle.id is null or v_battle.status <> 'lobby' or v_player_id is null or v_player_id <> v_battle.owner_player_id then
    raise exception 'Only the host can start an open lobby' using errcode = '42501';
  end if;

  v_starts_at := v_now + interval '3 seconds';
  v_ends_at := v_starts_at + pg_catalog.make_interval(secs => v_battle.duration_seconds);

  update public.battles
  set status = 'countdown', starts_at = v_starts_at, ends_at = v_ends_at
  where id = p_battle_id;

  update public.battle_participants bp
  set status = 'playing'
  where bp.battle_id = p_battle_id and bp.status in ('joined', 'ready');

  return query select p_battle_id, v_starts_at, v_ends_at, v_now;
end;
$$;

create or replace function public.activate_battle(p_battle_id uuid, p_guest_token text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if not exists (
    select 1 from public.battle_players p
    where p.battle_id = p_battle_id
      and (
        (v_uid is not null and p.user_id = v_uid)
        or (p_guest_token is not null and p.guest_token_hash = pg_catalog.md5(p_guest_token))
      )
  ) then
    raise exception 'Battle participant required' using errcode = '42501';
  end if;

  update public.battles b
  set status = 'live'
  where b.id = p_battle_id
    and b.status = 'countdown'
    and b.starts_at <= clock_timestamp()
    and b.ends_at > clock_timestamp();

  return found;
end;
$$;

create or replace function public.record_battle_rep(p_battle_id uuid, p_event_id uuid, p_guest_token text)
returns table (reps integer, recorded_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_player public.battle_players%rowtype;
  v_inserted_at timestamptz;
  v_reps integer;
begin
  if p_event_id is null then
    raise exception 'Rep event id is required' using errcode = '22023';
  end if;

  select p.* into v_player
  from public.battle_players p
  join public.battles b on b.id = p.battle_id
  where p.battle_id = p_battle_id
    and (
      (v_uid is not null and p.user_id = v_uid)
      or (p_guest_token is not null and p.guest_token_hash = pg_catalog.md5(p_guest_token))
    )
    and b.status in ('countdown', 'live')
    and b.starts_at <= clock_timestamp()
    and b.ends_at > clock_timestamp()
  for update of p;

  if not found then
    raise exception 'Battle is not live for this player' using errcode = '42501';
  end if;

  insert into public.battle_reps (battle_id, player_id, event_id)
  values (p_battle_id, v_player.id, p_event_id)
  on conflict (player_id, event_id) do nothing
  returning battle_reps.recorded_at into v_inserted_at;

  if v_inserted_at is not null then
    update public.battle_players bpl
    set reps = bpl.reps + 1, form_score = 100
    where bpl.id = v_player.id
    returning bpl.reps into v_reps;

    begin
      perform realtime.send(
        pg_catalog.jsonb_build_object(
          'player_id', v_player.id,
          'event_id', p_event_id,
          'user', v_player.display_name,
          'reps', v_reps,
          'ts', v_inserted_at
        ),
        'rep',
        'battle:' || p_battle_id::text,
        true
      );
    exception when others then
      null;
    end;
  else
    select p.reps into v_reps from public.battle_players p where p.id = v_player.id;
    select r.recorded_at into v_inserted_at
    from public.battle_reps r
    where r.player_id = v_player.id and r.event_id = p_event_id;
  end if;

  return query select v_reps, v_inserted_at;
end;
$$;

create or replace function public.get_battle_room(p_code text, p_guest_token text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_battle public.battles%rowtype;
  v_battle_id uuid;
  v_code text;
  v_players jsonb;
begin
  select bi.battle_id, bi.code into v_battle_id, v_code
  from public.battle_invites bi
  where bi.code = pg_catalog.upper(pg_catalog.btrim(p_code))
    and bi.revoked_at is null
    and bi.expires_at > clock_timestamp()
  order by bi.created_at desc
  limit 1;

  if v_battle_id is null then
    return null;
  end if;

  select b.* into v_battle from public.battles b where b.id = v_battle_id;
  if not found then
    return null;
  end if;

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', p.id,
        'participant_id', p.participant_id,
        'display_name', p.display_name,
        'reps', p.reps,
        'form_score', p.form_score,
        'joined_at', p.joined_at,
        'is_host', p.is_host
      )
      order by p.reps desc, p.joined_at asc
    ),
    '[]'::jsonb
  )
  into v_players
  from public.battle_players p
  where p.battle_id = v_battle.id;

  return pg_catalog.jsonb_build_object(
    'id', v_battle.id,
    'code', v_code,
    'owner_id', v_battle.owner_id,
    'owner_player_id', v_battle.owner_player_id,
    'viewer_player_id', (
      select p.id
      from public.battle_players p
      where p.battle_id = v_battle.id
        and (
          (p.user_id is not null and p.user_id = (select auth.uid()))
          or (p_guest_token is not null and p.guest_token_hash = pg_catalog.md5(p_guest_token))
        )
      limit 1
    ),
    'exercise', v_battle.exercise,
    'duration_seconds', v_battle.duration_seconds,
    'max_players', v_battle.max_players,
    'status', v_battle.status,
    'starts_at', v_battle.starts_at,
    'ends_at', v_battle.ends_at,
    'server_now', clock_timestamp(),
    'players', v_players
  );
end;
$$;

create or replace function public.finish_battle(p_battle_id uuid, p_guest_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_battle public.battles%rowtype;
  v_code text;
begin
  if not exists (
    select 1 from public.battle_players p
    where p.battle_id = p_battle_id
      and (
        (v_uid is not null and p.user_id = v_uid)
        or (p_guest_token is not null and p.guest_token_hash = pg_catalog.md5(p_guest_token))
      )
  ) then
    raise exception 'Battle participant required' using errcode = '42501';
  end if;

  select b.* into v_battle
  from public.battles b
  where b.id = p_battle_id
  for update;

  if not found or v_battle.status not in ('countdown', 'live', 'completed') then
    raise exception 'Battle cannot be finished' using errcode = '22023';
  end if;
  if v_battle.ends_at is null or v_battle.ends_at > clock_timestamp() then
    raise exception 'Battle timer has not ended' using errcode = '22023';
  end if;

  if v_battle.status <> 'completed' then
    update public.battle_players p
    set reps = coalesce((
          select pg_catalog.count(*)::integer
          from public.battle_reps r
          where r.player_id = p.id
        ), 0),
        form_score = case when exists (
          select 1 from public.battle_reps r where r.player_id = p.id
        ) then 100 else 0 end
    where p.battle_id = p_battle_id;

    with final_scores as (
      select
        p.participant_id,
        p.reps,
        p.form_score,
        dense_rank() over (order by p.reps desc)::smallint as placement
      from public.battle_players p
      where p.battle_id = p_battle_id
    )
    update public.battle_participants bp
    set reps = final_scores.reps,
        form_score = final_scores.form_score,
        placement = final_scores.placement,
        status = 'finished',
        completed_at = clock_timestamp()
    from final_scores
    where bp.id = final_scores.participant_id;

    update public.battles
    set status = 'completed'
    where id = p_battle_id;
  end if;

  select bi.code into v_code
  from public.battle_invites bi
  where bi.battle_id = p_battle_id
    and bi.revoked_at is null
  order by bi.created_at desc
  limit 1;

  return public.get_battle_room(v_code, p_guest_token);
end;
$$;

create or replace function private.is_active_battle_topic(p_topic text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.battles b
    join public.battle_invites bi on bi.battle_id = b.id
    where p_topic = 'battle:' || b.id::text
      and bi.revoked_at is null
      and bi.expires_at > now()
  );
$$;

create or replace function private.is_persisted_battle_rep_topic(p_topic text, p_payload jsonb)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_player_id uuid;
  v_event_id uuid;
begin
  if p_topic not like 'battle:%' or p_payload is null then
    return false;
  end if;
  begin
    v_player_id := (p_payload ->> 'player_id')::uuid;
    v_event_id := (p_payload ->> 'event_id')::uuid;
  exception when invalid_text_representation then
    return false;
  end;

  return exists (
    select 1
    from public.battle_reps r
    join public.battle_players p on p.id = r.player_id
    where p.id = v_player_id
      and p.battle_id::text = pg_catalog.substr(p_topic, 8)
      and r.event_id = v_event_id
  );
end;
$$;

grant usage on schema private to anon, authenticated;
grant execute on function private.is_active_battle_topic(text) to anon, authenticated;
grant execute on function private.is_persisted_battle_rep_topic(text, jsonb) to anon, authenticated;

drop policy if exists "Rep Royale listeners read active battle channels" on realtime.messages;
create policy "Rep Royale listeners read active battle channels"
  on realtime.messages for select to anon, authenticated using (
    extension in ('broadcast', 'presence')
    and (select private.is_active_battle_topic((select realtime.topic())))
  );

drop policy if exists "Rep Royale players publish battle channels" on realtime.messages;
create policy "Rep Royale players publish battle channels"
  on realtime.messages for insert to anon, authenticated with check (
    (
      extension = 'presence'
      and (select private.is_active_battle_topic((select realtime.topic())))
    )
    or (
      extension = 'broadcast'
      and event = 'rep'
      and (select private.is_persisted_battle_rep_topic((select realtime.topic()), payload))
    )
  );

revoke all on function private.generate_battle_join_code() from public, anon, authenticated;
revoke all on function private.create_default_battle_invite() from public, anon, authenticated;
revoke all on function private.is_active_battle_topic(text) from public, anon, authenticated;
revoke all on function private.is_persisted_battle_rep_topic(text, jsonb) from public, anon, authenticated;
grant execute on function private.is_active_battle_topic(text) to anon, authenticated;
grant execute on function private.is_persisted_battle_rep_topic(text, jsonb) to anon, authenticated;

revoke all on function public.create_royale_battle(text, text, integer) from public, anon;
revoke all on function public.register_battle_player(uuid, text) from public, anon;
revoke all on function public.create_royale_guest_battle(text, text, integer, text) from public;
revoke all on function public.join_royale_battle(text, text, text) from public;
revoke all on function public.set_battle_exercise(uuid, text, text) from public;
revoke all on function public.start_battle(uuid, text) from public;
revoke all on function public.activate_battle(uuid, text) from public;
revoke all on function public.record_battle_rep(uuid, uuid, text) from public;
revoke all on function public.get_battle_room(text, text) from public;
revoke all on function public.finish_battle(uuid, text) from public;
grant execute on function public.create_royale_battle(text, text, integer) to authenticated;
grant execute on function public.register_battle_player(uuid, text) to authenticated;
grant execute on function public.create_royale_guest_battle(text, text, integer, text) to anon, authenticated;
grant execute on function public.join_royale_battle(text, text, text) to anon, authenticated;
grant execute on function public.set_battle_exercise(uuid, text, text) to anon, authenticated;
grant execute on function public.start_battle(uuid, text) to anon, authenticated;
grant execute on function public.activate_battle(uuid, text) to anon, authenticated;
grant execute on function public.record_battle_rep(uuid, uuid, text) to anon, authenticated;
grant execute on function public.get_battle_room(text, text) to anon, authenticated;
grant execute on function public.finish_battle(uuid, text) to anon, authenticated;
