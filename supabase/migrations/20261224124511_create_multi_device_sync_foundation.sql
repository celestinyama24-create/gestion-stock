create table public.boutiques (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 2 and 100),
  owner_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

create table public.boutique_members (
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','admin','editor','viewer')),
  created_at timestamptz not null default now(),
  primary key (boutique_id, user_id)
);

create table public.boutique_snapshots (
  boutique_id uuid primary key references public.boutiques(id) on delete cascade,
  data jsonb not null default '{"produits":[],"ventes":[],"depenses":[],"taux":0}'::jsonb
    check (jsonb_typeof(data) = 'object'),
  version bigint not null default 1 check (version > 0),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);

create index boutique_members_user_id_idx on public.boutique_members(user_id);

create or replace function public.is_boutique_member(p_boutique_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id and m.user_id = (select auth.uid())
  );
$$;

create or replace function public.can_edit_boutique(p_boutique_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.boutique_members m
    where m.boutique_id = p_boutique_id
      and m.user_id = (select auth.uid())
      and m.role in ('owner','admin','editor')
  );
$$;

alter table public.boutiques enable row level security;
alter table public.boutique_members enable row level security;
alter table public.boutique_snapshots enable row level security;

create policy "Members can view their boutiques"
on public.boutiques for select to authenticated
using (public.is_boutique_member(id));

create policy "Members can view boutique membership"
on public.boutique_members for select to authenticated
using (public.is_boutique_member(boutique_id));

create policy "Members can view boutique snapshot"
on public.boutique_snapshots for select to authenticated
using (public.is_boutique_member(boutique_id));

revoke all on public.boutiques from anon, authenticated;
revoke all on public.boutique_members from anon, authenticated;
revoke all on public.boutique_snapshots from anon, authenticated;
grant select on public.boutiques, public.boutique_members, public.boutique_snapshots to authenticated;

create or replace function public.create_boutique(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_boutique_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_name is null or char_length(trim(p_name)) < 2 or char_length(trim(p_name)) > 100 then
    raise exception 'Boutique name must contain 2 to 100 characters' using errcode = '22023';
  end if;

  insert into public.boutiques(name, owner_id)
  values (trim(p_name), v_user_id)
  returning id into v_boutique_id;

  insert into public.boutique_members(boutique_id, user_id, role)
  values (v_boutique_id, v_user_id, 'owner');

  insert into public.boutique_snapshots(boutique_id, updated_by)
  values (v_boutique_id, v_user_id);

  return v_boutique_id;
end;
$$;

create or replace function public.write_boutique_snapshot(
  p_boutique_id uuid,
  p_data jsonb,
  p_expected_version bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current public.boutique_snapshots%rowtype;
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.can_edit_boutique(p_boutique_id) then
    raise exception 'You do not have permission to edit this boutique' using errcode = '42501';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object'
     or jsonb_typeof(p_data->'produits') <> 'array'
     or jsonb_typeof(p_data->'ventes') <> 'array'
     or (p_data ? 'depenses' and jsonb_typeof(p_data->'depenses') <> 'array') then
    raise exception 'Invalid boutique data format' using errcode = '22023';
  end if;

  select * into v_current
  from public.boutique_snapshots
  where boutique_id = p_boutique_id
  for update;

  if not found then
    raise exception 'Boutique snapshot not found' using errcode = 'P0002';
  end if;

  if v_current.version <> p_expected_version then
    return jsonb_build_object(
      'status', 'conflict',
      'version', v_current.version,
      'data', v_current.data,
      'updated_at', v_current.updated_at
    );
  end if;

  update public.boutique_snapshots
  set data = p_data - 'pin' - 'pinHash' - 'pinSalt' - 'pinInitial',
      version = version + 1,
      updated_at = now(),
      updated_by = v_user_id
  where boutique_id = p_boutique_id
  returning * into v_current;

  return jsonb_build_object(
    'status', 'saved',
    'version', v_current.version,
    'updated_at', v_current.updated_at
  );
end;
$$;

revoke all on function public.create_boutique(text) from public, anon;
revoke all on function public.write_boutique_snapshot(uuid, jsonb, bigint) from public, anon;
grant execute on function public.create_boutique(text) to authenticated;
grant execute on function public.write_boutique_snapshot(uuid, jsonb, bigint) to authenticated;
