-- Rep events are broadcast by the validated database function after it persists the event.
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
    select p.reps into v_reps
    from public.battle_players p
    where p.id = v_player.id;

    select r.recorded_at into v_inserted_at
    from public.battle_reps r
    where r.player_id = v_player.id and r.event_id = p_event_id;
  end if;

  return query select v_reps, v_inserted_at;
end;
$$;
