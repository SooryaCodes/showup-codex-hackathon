-- crew_feed: one winner row per battle (ties no longer duplicate the feed item)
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
      (select string_agg(pp.display_name || ' ' || bp.reps, ' · ' order by bp.reps desc)
         from public.battle_participants bp join public.profiles pp on pp.id = bp.user_id where bp.battle_id = b.id),
      null, w.reps
    from public.battles b
    join lateral (
      select bp.user_id, bp.reps from public.battle_participants bp
      where bp.battle_id = b.id and bp.placement is not null
      order by bp.placement, bp.reps desc, bp.completed_at limit 1) w on true
    join public.profiles p on p.id = w.user_id
    where b.crew_id = p_crew_id and b.status = 'completed'
  ) f
  where private.is_crew_member(p_crew_id)
  order by 5 desc limit greatest(1, least(p_limit, 100));
$$;
