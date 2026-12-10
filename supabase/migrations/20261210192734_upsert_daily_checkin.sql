-- Keep user_id immutable to clients while supporting an idempotent daily check-in.
create or replace function public.upsert_daily_checkin(
  p_check_in_date date,
  p_check_in_type text,
  p_mood smallint,
  p_energy smallint,
  p_note text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  insert into public.check_ins (user_id, check_in_date, check_in_type, mood, energy, note)
  values (v_uid, p_check_in_date, p_check_in_type, p_mood, p_energy, p_note)
  on conflict (user_id, check_in_date, check_in_type)
  do update set mood = excluded.mood, energy = excluded.energy, note = excluded.note
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.upsert_daily_checkin(date, text, smallint, smallint, text) from public, anon;
grant execute on function public.upsert_daily_checkin(date, text, smallint, smallint, text) to authenticated;
