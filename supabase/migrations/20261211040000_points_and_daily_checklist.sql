-- Points for everything you log, levels, and today's checklist (one call for web and iOS).
create or replace function public.my_progress(p_tz text default 'Asia/Kolkata')
returns table (
  points integer, level integer, level_floor integer, next_level integer,
  today_checked_in boolean, today_photo boolean, today_meals integer,
  today_protein integer, protein_target integer, today_moved boolean, today_points integer
)
language sql stable security definer set search_path = '' as $$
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
  bt as (select (coalesce(bp.completed_at, now()) at time zone (select z from tz))::date as day,
                count(*) as played, count(*) filter (where bp.placement = 1) as won, coalesce(sum(bp.reps), 0) as reps
         from public.battle_participants bp, me where bp.user_id = me.id and bp.completed_at is not null group by 1),
  ac as (select count(*) as joined from public.activity_participants ap, me where ap.user_id = me.id),
  per_day as (
    select day,
      sum(pts)::int as pts
    from (
      select day, 10 + case when photo then 5 else 0 end as pts from ci
      union all select day, 5 * least(meals, 4)::int from ml
      union all select day, 10 from pr where grams >= (select g from target)
      union all select day, (15 * played + 10 * won + reps / 10)::int from bt
    ) x group by day
  ),
  total as (select coalesce(sum(pts), 0)::int + 5 * (select joined from ac)::int as p from per_day)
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
$$;

revoke all on function public.my_progress(text) from public, anon;
grant execute on function public.my_progress(text) to authenticated;
