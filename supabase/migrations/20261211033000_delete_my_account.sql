-- Lets a signed-in person delete their own account (required by the App Store).
-- Photos are removed by the app through the Storage API before this runs.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_crew record;
  v_heir uuid;
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if exists (select 1 from public.profiles where id = v_uid and is_demo) then
    raise exception 'The demo account cannot be deleted' using errcode = '42501';
  end if;

  -- Hand each crew this person owns to the longest-standing other member, so the crew survives.
  for v_crew in select c.id from public.crews c where c.owner_id = v_uid loop
    select m.user_id into v_heir
    from public.crew_members m
    where m.crew_id = v_crew.id and m.user_id <> v_uid
    order by m.joined_at asc
    limit 1;
    if v_heir is not null then
      update public.crews set owner_id = v_heir where id = v_crew.id;
      update public.crew_members set role = 'owner' where crew_id = v_crew.id and user_id = v_heir;
    end if;
  end loop;

  delete from auth.users where id = v_uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
