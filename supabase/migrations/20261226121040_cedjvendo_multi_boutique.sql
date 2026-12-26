-- CedjVendo: première base cloud multi-boutiques.
-- Toutes les autorisations sont contrôlées côté PostgreSQL (RLS + fonctions RPC).

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.boutiques (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

create table public.boutique_members (
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','admin','editor','viewer')),
  created_at timestamptz not null default now(),
  primary key (boutique_id, user_id)
);
create index boutique_members_user_idx on public.boutique_members(user_id);

create table public.boutique_snapshots (
  boutique_id uuid primary key references public.boutiques(id) on delete cascade,
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
  version bigint not null default 1 check (version > 0),
  updated_at timestamptz not null default now()
);

create table public.boutique_messages (
  id uuid primary key default gen_random_uuid(),
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete restrict,
  sender_email text not null default '',
  content text not null check (length(trim(content)) between 1 and 5000),
  created_at timestamptz not null default now()
);
create index boutique_messages_boutique_created_idx
  on public.boutique_messages(boutique_id, created_at desc);

create table public.boutique_message_reads (
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  message_id uuid not null references public.boutique_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (message_id, user_id)
);
create index boutique_message_reads_boutique_idx
  on public.boutique_message_reads(boutique_id, message_id);

create table public.boutique_notifications (
  id uuid primary key default gen_random_uuid(),
  boutique_id uuid not null references public.boutiques(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  message_id uuid references public.boutique_messages(id) on delete cascade,
  title text not null,
  body text not null default '',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index boutique_notifications_recipient_created_idx
  on public.boutique_notifications(recipient_id, created_at desc);

-- Fonctions internes : SECURITY DEFINER uniquement pour lire les appartenances
-- sans créer de récursion RLS. Le search_path est volontairement vide.
create or replace function private.boutique_role(p_boutique_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select bm.role
  from public.boutique_members bm
  where bm.boutique_id = p_boutique_id
    and bm.user_id = (select auth.uid())
  limit 1
$$;

create or replace function private.is_boutique_member(p_boutique_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.boutique_members bm
    where bm.boutique_id = p_boutique_id
      and bm.user_id = (select auth.uid())
  )
$$;

create or replace function private.can_write_boutique(p_boutique_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.boutique_role(p_boutique_id) in ('owner','admin','editor'), false)
$$;

create or replace function private.can_manage_boutique(p_boutique_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.boutique_role(p_boutique_id) in ('owner','admin'), false)
$$;

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.boutique_role(uuid) to authenticated;
grant execute on function private.is_boutique_member(uuid) to authenticated;
grant execute on function private.can_write_boutique(uuid) to authenticated;
grant execute on function private.can_manage_boutique(uuid) to authenticated;

alter table public.boutiques enable row level security;
alter table public.boutique_members enable row level security;
alter table public.boutique_snapshots enable row level security;
alter table public.boutique_messages enable row level security;
alter table public.boutique_message_reads enable row level security;
alter table public.boutique_notifications enable row level security;

create policy boutiques_read_member on public.boutiques
  for select to authenticated
  using (private.is_boutique_member(id));

create policy boutique_members_read_self_or_manager on public.boutique_members
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.can_manage_boutique(boutique_id)
  );

create policy boutique_snapshots_read_member on public.boutique_snapshots
  for select to authenticated
  using (private.is_boutique_member(boutique_id));

create policy boutique_messages_read_member on public.boutique_messages
  for select to authenticated
  using (private.is_boutique_member(boutique_id));
create policy boutique_messages_insert_writer on public.boutique_messages
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and private.can_write_boutique(boutique_id)
  );

create policy boutique_message_reads_read_member on public.boutique_message_reads
  for select to authenticated
  using (private.is_boutique_member(boutique_id));
create policy boutique_message_reads_insert_self on public.boutique_message_reads
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and private.is_boutique_member(boutique_id)
    and exists (
      select 1 from public.boutique_messages m
      where m.id = message_id and m.boutique_id = boutique_id
        and m.user_id <> (select auth.uid())
    )
  );

create policy boutique_notifications_read_recipient on public.boutique_notifications
  for select to authenticated
  using (recipient_id = (select auth.uid()));
create policy boutique_notifications_update_recipient on public.boutique_notifications
  for update to authenticated
  using (recipient_id = (select auth.uid()))
  with check (recipient_id = (select auth.uid()));

-- Les écritures passent par les RPC contrôlées ; pas d'écriture directe sur
-- boutiques, membres ou instantanés depuis le client.
revoke all on public.boutiques, public.boutique_members,
  public.boutique_snapshots, public.boutique_messages,
  public.boutique_message_reads, public.boutique_notifications
  from anon, authenticated;
grant select on public.boutiques, public.boutique_members,
  public.boutique_snapshots, public.boutique_messages,
  public.boutique_message_reads, public.boutique_notifications
  to authenticated;
grant insert on public.boutique_messages, public.boutique_message_reads
  to authenticated;
grant update on public.boutique_notifications to authenticated;

create or replace function public.create_boutique(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_boutique_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentification requise' using errcode = '28000';
  end if;
  if p_name is null or length(trim(p_name)) not between 1 and 120 then
    raise exception 'Nom de boutique invalide' using errcode = '22023';
  end if;

  insert into public.boutiques(name, created_by)
  values (trim(p_name), v_user_id)
  returning id into v_boutique_id;

  insert into public.boutique_members(boutique_id, user_id, role)
  values (v_boutique_id, v_user_id, 'owner');

  insert into public.boutique_snapshots(boutique_id, data, version)
  values (v_boutique_id, '{}'::jsonb, 1);

  return v_boutique_id;
end;
$$;

create or replace function public.inviter_membre_boutique(
  p_boutique_id uuid, p_email text, p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_role text := private.boutique_role(p_boutique_id);
begin
  if auth.uid() is null then
    raise exception 'Authentification requise' using errcode = '28000';
  end if;
  if v_role not in ('owner','admin') then
    raise exception 'Droit insuffisant pour ajouter un membre' using errcode = '42501';
  end if;
  if p_role not in ('editor','viewer') then
    raise exception 'Rôle non autorisé' using errcode = '22023';
  end if;
  if p_email is null or length(trim(p_email)) = 0 then
    raise exception 'Adresse e-mail invalide' using errcode = '22023';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  limit 1;

  if v_user_id is null then
    raise exception 'Aucun compte CedjVendo ne correspond à cette adresse e-mail. Le membre doit d’abord créer son compte.' using errcode = 'P0002';
  end if;

  insert into public.boutique_members(boutique_id, user_id, role)
  values (p_boutique_id, v_user_id, p_role)
  on conflict (boutique_id, user_id)
  do update set role = excluded.role;
end;
$$;

create or replace function public.lister_membres_boutique(p_boutique_id uuid)
returns table(user_id uuid, email text, role text, created_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or private.boutique_role(p_boutique_id) not in ('owner','admin') then
    raise exception 'Droit insuffisant pour consulter les membres' using errcode = '42501';
  end if;

  return query
  select bm.user_id, u.email::text, bm.role, bm.created_at
  from public.boutique_members bm
  join auth.users u on u.id = bm.user_id
  where bm.boutique_id = p_boutique_id
  order by bm.created_at;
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
declare
  v_actor_role text := private.boutique_role(p_boutique_id);
  v_target_role text;
begin
  if auth.uid() is null or v_actor_role not in ('owner','admin') then
    raise exception 'Droit insuffisant' using errcode = '42501';
  end if;
  if p_role not in ('editor','viewer') then
    raise exception 'Rôle non autorisé' using errcode = '22023';
  end if;
  select bm.role into v_target_role
  from public.boutique_members bm
  where bm.boutique_id = p_boutique_id and bm.user_id = p_user_id;
  if v_target_role is null then
    raise exception 'Membre introuvable' using errcode = 'P0002';
  end if;
  if v_target_role in ('owner','admin') then
    raise exception 'Le rôle du propriétaire ou administrateur protégé ne peut pas être modifié ici' using errcode = '42501';
  end if;
  update public.boutique_members
  set role = p_role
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
declare
  v_actor_role text := private.boutique_role(p_boutique_id);
  v_target_role text;
begin
  if auth.uid() is null or v_actor_role not in ('owner','admin') then
    raise exception 'Droit insuffisant' using errcode = '42501';
  end if;
  select bm.role into v_target_role
  from public.boutique_members bm
  where bm.boutique_id = p_boutique_id and bm.user_id = p_user_id;
  if v_target_role is null then
    raise exception 'Membre introuvable' using errcode = 'P0002';
  end if;
  if v_target_role in ('owner','admin') then
    raise exception 'Le propriétaire ou administrateur protégé ne peut pas être retiré ici' using errcode = '42501';
  end if;
  delete from public.boutique_members
  where boutique_id = p_boutique_id and user_id = p_user_id;
end;
$$;

create or replace function public.write_boutique_snapshot(
  p_boutique_id uuid, p_data jsonb, p_expected_version bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current public.boutique_snapshots%rowtype;
begin
  if auth.uid() is null or not private.can_write_boutique(p_boutique_id) then
    raise exception 'Droit insuffisant pour modifier cette boutique' using errcode = '42501';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then
    raise exception 'Instantané invalide' using errcode = '22023';
  end if;

  select * into v_current
  from public.boutique_snapshots
  where boutique_id = p_boutique_id
  for update;

  if not found then
    raise exception 'Instantané introuvable' using errcode = 'P0002';
  end if;

  if v_current.version <> p_expected_version then
    return jsonb_build_object(
      'status', 'conflict',
      'version', v_current.version,
      'data', v_current.data
    );
  end if;

  update public.boutique_snapshots
  set data = p_data, version = version + 1, updated_at = now()
  where boutique_id = p_boutique_id
  returning version into v_current.version;

  return jsonb_build_object('status', 'saved', 'version', v_current.version);
end;
$$;

-- Notifications générées à l'insertion d'un message, uniquement pour les
-- autres membres de la boutique. La lecture reste limitée au destinataire.
create or replace function private.notify_boutique_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.boutique_notifications(
    boutique_id, recipient_id, message_id, title, body
  )
  select new.boutique_id, bm.user_id, new.id, 'Nouveau message',
         left(new.sender_email || ' : ' || new.content, 240)
  from public.boutique_members bm
  where bm.boutique_id = new.boutique_id
    and bm.user_id <> new.user_id;
  return new;
end;
$$;
revoke all on function private.notify_boutique_message() from public, anon, authenticated;
create trigger boutique_message_notification
after insert on public.boutique_messages
for each row execute function private.notify_boutique_message();

revoke all on function public.create_boutique(text) from public, anon;
revoke all on function public.inviter_membre_boutique(uuid,text,text) from public, anon;
revoke all on function public.lister_membres_boutique(uuid) from public, anon;
revoke all on function public.modifier_role_membre_boutique(uuid,uuid,text) from public, anon;
revoke all on function public.retirer_membre_boutique(uuid,uuid) from public, anon;
revoke all on function public.write_boutique_snapshot(uuid,jsonb,bigint) from public, anon;
grant execute on function public.create_boutique(text) to authenticated;
grant execute on function public.inviter_membre_boutique(uuid,text,text) to authenticated;
grant execute on function public.lister_membres_boutique(uuid) to authenticated;
grant execute on function public.modifier_role_membre_boutique(uuid,uuid,text) to authenticated;
grant execute on function public.retirer_membre_boutique(uuid,uuid) to authenticated;
grant execute on function public.write_boutique_snapshot(uuid,jsonb,bigint) to authenticated;

-- Publication Realtime : ajout conditionnel des tables écoutées par l'app.
do $$
declare
  t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['boutique_snapshots','boutique_messages','boutique_message_reads','boutique_notifications']
    loop
      if not exists (
        select 1 from pg_publication_tables
        where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
      ) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
end $$;
