-- Social: Discover activities, crew chat, live crew/profile stats

create table if not exists public.activities (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references auth.users(id) on delete cascade,
  host_label text check (host_label is null or char_length(host_label) <= 80),
  crew_id uuid references public.crews(id) on delete set null,
  title text not null check (char_length(title) between 1 and 120),
  category text not null check (category in ('Runs','Combat','Turf','Gym','Yoga')),
  starts_at timestamptz not null,
  location_name text check (location_name is null or char_length(location_name) <= 160),
  area text check (area is null or char_length(area) <= 80),
  distance_km numeric check (distance_km is null or distance_km >= 0),
  spots integer not null default 20 check (spots between 2 and 500),
  fee_inr integer not null default 0 check (fee_inr >= 0),
  visibility text not null default 'public' check (visibility in ('public','crew')),
  cover_path text,
  description text check (description is null or char_length(description) <= 1000),
  featured boolean not null default false,
  created_at timestamptz not null default now()
);
create table if not exists public.activity_participants (
  activity_id uuid not null references public.activities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'going' check (status in ('going','requested')),
  joined_at timestamptz not null default now(),
  primary key (activity_id, user_id)
);
alter table public.activities enable row level security;
alter table public.activity_participants enable row level security;

create policy "See public, hosted and crew activities" on public.activities for select to authenticated
  using (visibility = 'public' or host_id = (select auth.uid()) or (crew_id is not null and private.is_crew_member(crew_id)));
create policy "Host own activities" on public.activities for insert to authenticated
  with check (host_id = (select auth.uid()) and (crew_id is null or private.is_crew_member(crew_id)));
create policy "Hosts update activities" on public.activities for update to authenticated
  using (host_id = (select auth.uid())) with check (host_id = (select auth.uid()));
create policy "Hosts delete activities" on public.activities for delete to authenticated
  using (host_id = (select auth.uid()));
create policy "See activity attendees" on public.activity_participants for select to authenticated using (true);
create policy "Join activities yourself" on public.activity_participants for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "Leave activities yourself" on public.activity_participants for delete to authenticated
  using (user_id = (select auth.uid()));
grant select, insert, update, delete on public.activities, public.activity_participants to authenticated;

create table if not exists public.crew_messages (
  id uuid primary key default gen_random_uuid(),
  crew_id uuid not null references public.crews(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  kind text not null default 'text' check (kind in ('text','buddy','battle','system')),
  body text not null check (char_length(body) between 1 and 1000),
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists crew_messages_crew_created_idx on public.crew_messages (crew_id, created_at desc);
alter table public.crew_messages enable row level security;
create policy "Crew members read messages" on public.crew_messages for select to authenticated
  using (private.is_crew_member(crew_id));
create policy "Crew members post messages" on public.crew_messages for insert to authenticated
  with check (user_id = (select auth.uid()) and kind = 'text' and private.is_crew_member(crew_id));
grant select, insert on public.crew_messages to authenticated;
do $$ begin
  alter publication supabase_realtime add table public.crew_messages;
exception when duplicate_object then null; when undefined_object then null; end $$;

-- current streak for a user: consecutive check-in days ending today or yesterday
create or replace function private.user_streak(p_user uuid)
returns integer language sql stable security definer set search_path = '' as $$
  with d as (select distinct check_in_date as day from public.check_ins where user_id = p_user),
  g as (select day, day - (row_number() over (order by day))::int as grp from d),
  runs as (select grp, max(day) as last_day, count(*)::int as len from g group by grp)
  select coalesce((select len from runs where last_day >= current_date - 1 order by last_day desc limit 1), 0);
$$;

create or replace function public.crew_overview(p_crew_id uuid)
returns table (
  user_id uuid, display_name text, handle text, avatar_url text, role text,
  streak integer, checked_in_today boolean, last_check_in timestamptz,
  week_sessions integer, week_reps integer, total_reps integer, battles_won integer, battles_played integer,
  latest_photo text, latest_caption text
) language sql stable security definer set search_path = '' as $$
  select m.user_id, p.display_name, p.handle, p.avatar_url, m.role,
    private.user_streak(m.user_id),
    exists (select 1 from public.check_ins c where c.user_id = m.user_id and c.check_in_date = current_date),
    (select max(c.created_at) from public.check_ins c where c.user_id = m.user_id),
    (select count(*)::int from public.workout_sessions s where s.user_id = m.user_id and s.started_at >= date_trunc('week', now())),
    (select coalesce(sum(s.claimed_reps),0)::int from public.workout_sessions s where s.user_id = m.user_id and s.started_at >= date_trunc('week', now()) and s.verification_status = 'verified'),
    (select coalesce(sum(s.claimed_reps),0)::int from public.workout_sessions s where s.user_id = m.user_id and s.verification_status = 'verified'),
    (select count(*)::int from public.battle_participants bp where bp.user_id = m.user_id and bp.placement = 1),
    (select count(*)::int from public.battle_participants bp where bp.user_id = m.user_id and bp.completed_at is not null),
    (select c.photo_path from public.check_ins c where c.user_id = m.user_id and c.photo_path is not null order by c.check_in_date desc limit 1),
    (select c.caption from public.check_ins c where c.user_id = m.user_id order by c.check_in_date desc limit 1)
  from public.crew_members m join public.profiles p on p.id = m.user_id
  where m.crew_id = p_crew_id and private.is_crew_member(p_crew_id)
  order by private.user_streak(m.user_id) desc;
$$;

create or replace function public.crew_feed(p_crew_id uuid, p_limit integer default 30)
returns table (kind text, item_id uuid, user_id uuid, display_name text, at timestamptz,
  title text, detail text, photo_path text, value integer)
language sql stable security definer set search_path = '' as $$
  select * from (
    select 'checkin'::text, c.id, c.user_id, p.display_name, c.created_at,
      coalesce(c.caption, 'Checked in'), c.note, c.photo_path, private.user_streak(c.user_id)
    from public.check_ins c join public.crew_members m on m.user_id = c.user_id and m.crew_id = p_crew_id
    join public.profiles p on p.id = c.user_id
    where c.check_in_date >= current_date - 7
    union all
    select 'battle', b.id, w.user_id, p.display_name, coalesce(b.ends_at, b.updated_at),
      initcap(b.exercise) || ' · ' || b.duration_seconds || 's',
      (select string_agg(pp.display_name || ' ' || bp.reps, ' · ' order by bp.placement)
         from public.battle_participants bp join public.profiles pp on pp.id = bp.user_id where bp.battle_id = b.id),
      null, w.reps
    from public.battles b
    join public.battle_participants w on w.battle_id = b.id and w.placement = 1
    join public.profiles p on p.id = w.user_id
    where b.crew_id = p_crew_id and b.status = 'completed'
  ) f
  where private.is_crew_member(p_crew_id)
  order by 5 desc limit greatest(1, least(p_limit, 100));
$$;

create or replace function public.my_stats()
returns table (streak integer, best_streak integer, check_ins integer, photo_days integer, protein_days integer,
  verified_reps integer, battles_played integer, battles_won integer, start_weight numeric, current_weight numeric)
language sql stable security definer set search_path = '' as $$
  with me as (select (select auth.uid()) as id),
  d as (select distinct check_in_date as day from public.check_ins, me where user_id = me.id),
  g as (select day - (row_number() over (order by day))::int as grp from d),
  protein as (
    select date(ml.eaten_at) as day, sum(mi.protein_g) as grams
    from public.meals ml join public.meal_items mi on mi.meal_id = ml.id, me
    where ml.user_id = me.id group by 1)
  select private.user_streak(me.id),
    coalesce((select max(cnt)::int from (select count(*) cnt from g group by grp) x), 0),
    (select count(*)::int from d),
    (select count(*)::int from public.check_ins c where c.user_id = me.id and c.photo_path is not null),
    (select count(*)::int from protein, public.profiles pr where pr.id = me.id and protein.grams >= coalesce(pr.protein_target_g, 120)),
    (select coalesce(sum(claimed_reps),0)::int from public.workout_sessions s where s.user_id = me.id and s.verification_status = 'verified'),
    (select count(*)::int from public.battle_participants bp where bp.user_id = me.id and bp.completed_at is not null),
    (select count(*)::int from public.battle_participants bp where bp.user_id = me.id and bp.placement = 1),
    (select coalesce(pr.start_weight_kg, (select c.weight_kg from public.check_ins c where c.user_id = me.id and c.weight_kg is not null order by c.check_in_date asc limit 1)) from public.profiles pr where pr.id = me.id),
    (select c.weight_kg from public.check_ins c where c.user_id = me.id and c.weight_kg is not null order by c.check_in_date desc limit 1)
  from me where me.id is not null;
$$;

create or replace function public.head_to_head(p_other uuid)
returns table (battles integer, my_wins integer, their_wins integer, last_exercise text, my_reps integer, their_reps integer, last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  with shared as (
    select b.id, b.exercise, b.ends_at, a.reps a_reps, o.reps o_reps, a.placement a_place, o.placement o_place
    from public.battles b
    join public.battle_participants a on a.battle_id = b.id and a.user_id = (select auth.uid())
    join public.battle_participants o on o.battle_id = b.id and o.user_id = p_other
    where b.status = 'completed')
  select (select count(*)::int from shared),
    (select count(*)::int from shared where a_place < o_place),
    (select count(*)::int from shared where o_place < a_place),
    l.exercise, l.a_reps, l.o_reps, l.ends_at
  from (select 1) one left join lateral (select * from shared order by ends_at desc limit 1) l on true;
$$;

revoke all on function private.user_streak(uuid) from public, anon;
grant execute on function public.crew_overview(uuid), public.crew_feed(uuid, integer), public.my_stats(), public.head_to_head(uuid) to authenticated;
revoke execute on function public.crew_overview(uuid), public.crew_feed(uuid, integer), public.my_stats(), public.head_to_head(uuid) from anon;
