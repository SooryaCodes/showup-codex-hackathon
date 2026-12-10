-- Rep Royale battles now count toward points, the daily "Move" item and profile stats.
-- Royale players live in battle_players; link them to the signed-in account when there is one.

create or replace function private.battle_player_owner()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if new.user_id is null then
    new.user_id := (select auth.uid());
  end if;
  return new;
end;
$$;

drop trigger if exists battle_players_owner on public.battle_players;
create trigger battle_players_owner
  before insert on public.battle_players
  for each row execute function private.battle_player_owner();

-- Royale results for the signed-in user: one row per completed battle.
create or replace function private.my_royale_results(p_user uuid)
returns table(ended_at timestamptz, reps integer, won boolean, solo boolean)
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce(b.ends_at, b.updated_at),
         coalesce(bp.reps, 0),
         coalesce(bp.reps, 0) > 0
           and coalesce(bp.reps, 0) = (select max(coalesce(x.reps, 0)) from public.battle_players x where x.battle_id = b.id)
           and (select count(*) from public.battle_players x where x.battle_id = b.id) > 1,
         (select count(*) from public.battle_players x where x.battle_id = b.id) = 1
  from public.battle_players bp
  join public.battles b on b.id = bp.battle_id
  where bp.user_id = p_user and b.status = 'completed';
$$;

create or replace function public.my_progress(p_tz text default 'Asia/Kolkata')
returns table(points integer, level integer, level_floor integer, next_level integer, today_checked_in boolean, today_photo boolean, today_meals integer, today_protein integer, protein_target integer, today_moved boolean, today_points integer)
language sql
stable
security definer
set search_path to ''
as $function$
  with me as (select (select auth.uid()) as id),
  tz as (select coalesce(nullif(p_tz, ''), 'Asia/Kolkata') as z),
  today as (select (now() at time zone (select z from tz))::date as d),
  target as (select coalesce(pr.protein_target_g, 120) as g from public.profiles pr, me where pr.id = me.id),
  ci as (select c.check_in_date as day, bool_or(c.photo_path is not null) as photo
         from public.check_ins c, me where c.user_id = me.id group by 1),
  ml as (select (m.eaten_at at time zone (select z from tz))::date as day, count(*) as meals
         from public.meals m, me where m.user_id = me.id group by 1),
  pr as (select (m.eaten_at at time zone (select z from tz))::date as day, sum(coalesce(i.protein_g, 0)) as grams
         from public.meals m join public.meal_items i on i.meal_id = m.id, me where m.user_id = me.id group by 1),
  bt as (
    select day, sum(played)::int as played, sum(won)::int as won, sum(reps)::int as reps from (
      select (coalesce(bp.completed_at, now()) at time zone (select z from tz))::date as day,
             1 as played, (bp.placement = 1)::int as won, coalesce(bp.reps, 0) as reps
      from public.battle_participants bp, me where bp.user_id = me.id and bp.completed_at is not null
      union all
      select (r.ended_at at time zone (select z from tz))::date, 1, r.won::int, r.reps
      from me, private.my_royale_results(me.id) r
      where r.reps > 0
    ) x group by day
  ),
  ac as (select (ap.joined_at at time zone (select z from tz))::date as day, count(*) as joined
         from public.activity_participants ap, me where ap.user_id = me.id group by 1),
  per_day as (
    select day, sum(pts)::int as pts
    from (
      select day, 10 + case when photo then 5 else 0 end as pts from ci
      union all select day, 5 * least(meals, 4)::int from ml
      union all select day, 10 from pr where grams >= (select g from target)
      union all select day, (15 * played + 10 * won + reps / 10)::int from bt
      union all select day, (5 * joined)::int from ac
    ) x group by day
  ),
  total as (select coalesce(sum(pts), 0)::int as p from per_day)
  select
    (select p from total),
    ((select p from total) / 250) + 1,
    ((select p from total) / 250) * 250,
    ((select p from total) / 250 + 1) * 250,
    exists (select 1 from ci where day = (select d from today)),
    coalesce((select photo from ci where day = (select d from today)), false),
    coalesce((select meals from ml where day = (select d from today)), 0)::int,
    coalesce((select grams from pr where day = (select d from today)), 0)::int,
    (select g from target)::int,
    exists (select 1 from bt where day = (select d from today))
      or exists (select 1 from public.workout_sessions s, me where s.user_id = me.id
                 and (s.started_at at time zone (select z from tz))::date = (select d from today)),
    coalesce((select pts from per_day where day = (select d from today)), 0)
  from me where me.id is not null;
$function$;

create or replace function public.my_stats()
returns table(streak integer, best_streak integer, check_ins integer, photo_days integer, protein_days integer, verified_reps integer, battles_played integer, battles_won integer, start_weight numeric, current_weight numeric)
language sql
stable
security definer
set search_path to ''
as $function$
  with me as (select (select auth.uid()) as id),
  d as (select distinct check_in_date as day from public.check_ins, me where user_id = me.id),
  g as (select day - (row_number() over (order by day))::int as grp from d),
  protein as (
    select date(ml.eaten_at) as day, sum(mi.protein_g) as grams
    from public.meals ml join public.meal_items mi on mi.meal_id = ml.id, me
    where ml.user_id = me.id group by 1),
  royale as (select r.* from me, private.my_royale_results(me.id) r)
  select private.user_streak(me.id),
    coalesce((select max(cnt)::int from (select count(*) cnt from g group by grp) x), 0),
    (select count(*)::int from d),
    (select count(*)::int from public.check_ins c where c.user_id = me.id and c.photo_path is not null),
    (select count(*)::int from protein, public.profiles pr where pr.id = me.id and protein.grams >= coalesce(pr.protein_target_g, 120)),
    (select coalesce(sum(claimed_reps), 0)::int from public.workout_sessions s where s.user_id = me.id and s.verification_status = 'verified')
      + (select coalesce(sum(reps), 0)::int from royale),
    (select count(*)::int from public.battle_participants bp where bp.user_id = me.id and bp.completed_at is not null)
      + (select count(*)::int from royale),
    (select count(*)::int from public.battle_participants bp where bp.user_id = me.id and bp.placement = 1)
      + (select count(*)::int from royale where won),
    (select coalesce(pr.start_weight_kg, (select c.weight_kg from public.check_ins c where c.user_id = me.id and c.weight_kg is not null order by c.check_in_date asc limit 1)) from public.profiles pr where pr.id = me.id),
    (select c.weight_kg from public.check_ins c where c.user_id = me.id and c.weight_kg is not null order by c.check_in_date desc limit 1)
  from me where me.id is not null;
$function$;

revoke all on function private.my_royale_results(uuid) from public, anon, authenticated;
