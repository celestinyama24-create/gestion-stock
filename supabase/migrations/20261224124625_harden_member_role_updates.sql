create or replace function public.inviter_membre_boutique(
  p_boutique_id uuid,
  p_email text,
  p_role text default 'editor'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_inviteur uuid := (select auth.uid());
  v_invite uuid;
  v_role text := coalesce(p_role, 'editor');
begin
  if v_inviteur is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if v_role not in ('editor','viewer') then
    raise exception 'Only editor or viewer can be invited' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id
      and m.user_id = v_inviteur
      and m.role in ('owner','admin')
  ) then
    raise exception 'Only an owner or admin can invite members' using errcode = '42501';
  end if;

  select u.id into v_invite
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  limit 1;

  if v_invite is null then
    raise exception 'No registered account found for this email' using errcode = 'P0002';
  end if;
  if v_invite = v_inviteur then
    raise exception 'You are already a member' using errcode = '22023';
  end if;

  insert into public.boutique_members(boutique_id, user_id, role)
  values (p_boutique_id, v_invite, v_role)
  on conflict (boutique_id, user_id)
  do update set role = excluded.role
  where public.boutique_members.role in ('editor','viewer');
end;
$$;
