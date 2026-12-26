-- Administration de la boutique : le propriétaire consulte, change les rôles
-- lecteur/éditeur et retire les membres. Les rôles owner/admin sont protégés.
create or replace function public.lister_membres_boutique(p_boutique_id uuid)
returns table(user_id uuid, email text, role text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id
      and m.user_id = v_user_id
      and m.role = 'owner'
  ) then
    raise exception 'Only the boutique owner can manage members' using errcode = '42501';
  end if;
  return query
    select m.user_id, coalesce(u.email, ''), m.role, m.created_at
    from public.boutique_members m
    join auth.users u on u.id = m.user_id
    where m.boutique_id = p_boutique_id
    order by case m.role when 'owner' then 0 when 'admin' then 1 else 2 end, lower(u.email);
end;
$$;

create or replace function public.modifier_role_membre_boutique(
  p_boutique_id uuid, p_user_id uuid, p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_user_id uuid := (select auth.uid()); v_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_role not in ('editor','viewer') then
    raise exception 'Role must be editor or viewer' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id and m.user_id = v_user_id and m.role = 'owner'
  ) then
    raise exception 'Only the boutique owner can change member roles' using errcode = '42501';
  end if;
  select role into v_role from public.boutique_members
    where boutique_id = p_boutique_id and user_id = p_user_id;
  if v_role is null then raise exception 'Member not found' using errcode = 'P0002'; end if;
  if v_role in ('owner','admin') then
    raise exception 'Protected roles cannot be changed here' using errcode = '42501';
  end if;
  update public.boutique_members set role = p_role
    where boutique_id = p_boutique_id and user_id = p_user_id;
end;
$$;

create or replace function public.retirer_membre_boutique(
  p_boutique_id uuid, p_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_user_id uuid := (select auth.uid()); v_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id and m.user_id = v_user_id and m.role = 'owner'
  ) then
    raise exception 'Only the boutique owner can remove members' using errcode = '42501';
  end if;
  select role into v_role from public.boutique_members
    where boutique_id = p_boutique_id and user_id = p_user_id;
  if v_role is null then return; end if;
  if v_role in ('owner','admin') then
    raise exception 'Protected roles cannot be removed here' using errcode = '42501';
  end if;
  delete from public.boutique_members
    where boutique_id = p_boutique_id and user_id = p_user_id;
end;
$$;

revoke all on function public.lister_membres_boutique(uuid) from public, anon;
revoke all on function public.modifier_role_membre_boutique(uuid, uuid, text) from public, anon;
revoke all on function public.retirer_membre_boutique(uuid, uuid) from public, anon;
grant execute on function public.lister_membres_boutique(uuid) to authenticated;
grant execute on function public.modifier_role_membre_boutique(uuid, uuid, text) to authenticated;
grant execute on function public.retirer_membre_boutique(uuid, uuid) to authenticated;
