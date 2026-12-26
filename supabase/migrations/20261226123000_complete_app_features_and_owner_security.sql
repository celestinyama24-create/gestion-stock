-- Align the CedjVendo baseline with the previously implemented app features:
-- owner metadata, strict snapshot validation, sale notifications and owner-only
-- member administration. This migration is safe on an empty or already-created
-- CedjVendo database.

do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='boutiques' and column_name='created_by'
  ) and not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='boutiques' and column_name='owner_id'
  ) then
    alter table public.boutiques rename column created_by to owner_id;
  end if;
end $$;

alter table public.boutique_snapshots
  add column if not exists updated_by uuid references auth.users(id) on delete set null;
alter table public.boutique_snapshots
  alter column data set default '{"produits":[],"ventes":[],"depenses":[],"taux":0}'::jsonb;
update public.boutique_snapshots
set data = jsonb_build_object(
  'produits', coalesce(case when jsonb_typeof(data->'produits')='array' then data->'produits' end,'[]'::jsonb),
  'ventes', coalesce(case when jsonb_typeof(data->'ventes')='array' then data->'ventes' end,'[]'::jsonb),
  'depenses', coalesce(case when jsonb_typeof(data->'depenses')='array' then data->'depenses' end,'[]'::jsonb),
  'taux', coalesce(data->'taux','0'::jsonb)
)
where not (jsonb_typeof(data->'produits')='array' and jsonb_typeof(data->'ventes')='array');

alter table public.boutique_notifications add column if not exists event_key text;
create unique index if not exists boutique_notifications_recipient_event_key_uidx
  on public.boutique_notifications(recipient_id,event_key)
  where event_key is not null;

-- Keep notification updates restricted to the is_read flag.
revoke update on public.boutique_notifications from authenticated;
grant update (is_read) on public.boutique_notifications to authenticated;
drop policy if exists boutique_notifications_read_recipient on public.boutique_notifications;
drop policy if exists boutique_notifications_update_recipient on public.boutique_notifications;
create policy boutique_notifications_read_recipient on public.boutique_notifications
  for select to authenticated
  using (recipient_id=(select auth.uid()) and private.is_boutique_member(boutique_id));
create policy boutique_notifications_update_recipient on public.boutique_notifications
  for update to authenticated
  using (recipient_id=(select auth.uid()) and private.is_boutique_member(boutique_id))
  with check (recipient_id=(select auth.uid()) and private.is_boutique_member(boutique_id));

drop policy if exists boutique_messages_insert_writer on public.boutique_messages;
create policy boutique_messages_insert_writer on public.boutique_messages
  for insert to authenticated
  with check (
    user_id=(select auth.uid())
    and private.can_write_boutique(boutique_id)
    and sender_email=coalesce(auth.jwt()->>'email','')
  );

create or replace function private.create_boutique(p_name text)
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
    raise exception 'Authentification requise' using errcode='28000';
  end if;
  if p_name is null or length(trim(p_name)) not between 2 and 100 then
    raise exception 'Le nom doit contenir entre 2 et 100 caractères' using errcode='22023';
  end if;
  insert into public.boutiques(name,owner_id)
  values(trim(p_name),v_user_id)
  returning id into v_boutique_id;
  insert into public.boutique_members(boutique_id,user_id,role)
  values(v_boutique_id,v_user_id,'owner');
  insert into public.boutique_snapshots(boutique_id,data,version,updated_by)
  values(v_boutique_id,'{"produits":[],"ventes":[],"depenses":[],"taux":0}'::jsonb,1,v_user_id);
  return v_boutique_id;
end;
$$;

create or replace function private.inviter_membre_boutique(
  p_boutique_id uuid,p_email text,p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text := private.boutique_role(p_boutique_id);
  v_target uuid;
  v_existing_role text;
begin
  if v_actor is null then raise exception 'Authentification requise' using errcode='28000'; end if;
  if v_actor_role not in ('owner','admin') then
    raise exception 'Seul le propriétaire ou un administrateur peut ajouter un membre' using errcode='42501';
  end if;
  if p_role not in ('editor','viewer') then raise exception 'Rôle non autorisé' using errcode='22023'; end if;
  if p_email is null or length(trim(p_email))=0 then raise exception 'Adresse e-mail invalide' using errcode='22023'; end if;
  select u.id into v_target from auth.users u where lower(u.email)=lower(trim(p_email)) limit 1;
  if v_target is null then
    raise exception 'Aucun compte CedjVendo ne correspond à cette adresse. Le membre doit d’abord créer son compte.' using errcode='P0002';
  end if;
  if v_target=v_actor then raise exception 'Tu es déjà membre de cette boutique' using errcode='22023'; end if;
  select bm.role into v_existing_role from public.boutique_members bm
    where bm.boutique_id=p_boutique_id and bm.user_id=v_target;
  if v_existing_role in ('owner','admin') then
    raise exception 'Le rôle du propriétaire ou administrateur ne peut pas être remplacé par une invitation' using errcode='42501';
  end if;
  insert into public.boutique_members(boutique_id,user_id,role)
  values(p_boutique_id,v_target,p_role)
  on conflict(boutique_id,user_id) do update set role=excluded.role;
end;
$$;

create or replace function private.lister_membres_boutique(p_boutique_id uuid)
returns table(user_id uuid,email text,role text,created_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or private.boutique_role(p_boutique_id)<>'owner' then
    raise exception 'Seul le propriétaire peut administrer les membres' using errcode='42501';
  end if;
  return query
  select bm.user_id,coalesce(u.email,''),bm.role,bm.created_at
  from public.boutique_members bm
  join auth.users u on u.id=bm.user_id
  where bm.boutique_id=p_boutique_id
  order by case bm.role when 'owner' then 0 when 'admin' then 1 else 2 end,lower(u.email);
end;
$$;

create or replace function private.modifier_role_membre_boutique(
  p_boutique_id uuid,p_user_id uuid,p_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_target_role text;
begin
  if auth.uid() is null or private.boutique_role(p_boutique_id)<>'owner' then
    raise exception 'Seul le propriétaire peut modifier les rôles' using errcode='42501';
  end if;
  if p_role not in ('editor','viewer') then raise exception 'Rôle non autorisé' using errcode='22023'; end if;
  select role into v_target_role from public.boutique_members
    where boutique_id=p_boutique_id and user_id=p_user_id;
  if v_target_role is null then raise exception 'Membre introuvable' using errcode='P0002'; end if;
  if v_target_role in ('owner','admin') then
    raise exception 'Les rôles propriétaire et administrateur sont protégés' using errcode='42501';
  end if;
  update public.boutique_members set role=p_role
    where boutique_id=p_boutique_id and user_id=p_user_id;
end;
$$;

create or replace function private.retirer_membre_boutique(
  p_boutique_id uuid,p_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_target_role text;
begin
  if auth.uid() is null or private.boutique_role(p_boutique_id)<>'owner' then
    raise exception 'Seul le propriétaire peut retirer un membre' using errcode='42501';
  end if;
  select role into v_target_role from public.boutique_members
    where boutique_id=p_boutique_id and user_id=p_user_id;
  if v_target_role is null then return; end if;
  if v_target_role in ('owner','admin') then
    raise exception 'Le propriétaire et les administrateurs protégés ne peuvent pas être retirés ici' using errcode='42501';
  end if;
  delete from public.boutique_members
    where boutique_id=p_boutique_id and user_id=p_user_id;
end;
$$;

create or replace function private.write_boutique_snapshot(
  p_boutique_id uuid,p_data jsonb,p_expected_version bigint
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_current public.boutique_snapshots%rowtype;
  v_data jsonb;
begin
  if v_user_id is null then raise exception 'Authentification requise' using errcode='28000'; end if;
  if not private.can_write_boutique(p_boutique_id) then
    raise exception 'Droit insuffisant pour modifier cette boutique' using errcode='42501';
  end if;
  if p_data is null or jsonb_typeof(p_data)<>'object'
     or jsonb_typeof(p_data->'produits')<>'array'
     or jsonb_typeof(p_data->'ventes')<>'array'
     or (p_data ? 'depenses' and jsonb_typeof(p_data->'depenses')<>'array') then
    raise exception 'Format des données de boutique invalide' using errcode='22023';
  end if;
  v_data := p_data - 'pin' - 'pinHash' - 'pinSalt' - 'pinInitial'
                  - '_cloudBoutiqueId' - '_cloudVersion' - '_cloudRole';
  select * into v_current from public.boutique_snapshots
    where boutique_id=p_boutique_id for update;
  if not found then raise exception 'Instantané introuvable' using errcode='P0002'; end if;
  if v_current.version<>p_expected_version then
    return jsonb_build_object('status','conflict','version',v_current.version,'data',v_current.data);
  end if;
  update public.boutique_snapshots
    set data=v_data,version=version+1,updated_at=now(),updated_by=v_user_id
    where boutique_id=p_boutique_id returning * into v_current;
  return jsonb_build_object('status','saved','version',v_current.version);
end;
$$;

-- Notify every shop member when a new, non-cancelled sale appears in a synced
-- snapshot. event_key prevents duplicate notifications across repeated syncs.
create or replace function private.notify_new_sales_from_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sale jsonb;
  v_event_key text;
  v_seller text;
  v_line_count integer;
  v_quantity integer;
  v_amount text;
  v_currency text;
  v_body text;
  v_new_sales jsonb;
  v_old_sales jsonb;
begin
  v_new_sales := case when jsonb_typeof(new.data->'ventes')='array' then new.data->'ventes' else '[]'::jsonb end;
  v_old_sales := case when jsonb_typeof(old.data->'ventes')='array' then old.data->'ventes' else '[]'::jsonb end;
  for v_sale in select item.value from jsonb_array_elements(v_new_sales) as item(value)
  loop
    v_event_key := nullif(v_sale->>'id','');
    if v_event_key is null or length(v_event_key)>120 then continue; end if;
    if lower(coalesce(v_sale->>'annulee','false'))='true' then continue; end if;
    if exists(select 1 from jsonb_array_elements(v_old_sales) as prev(value) where prev.value->>'id'=v_event_key) then
      continue;
    end if;
    v_seller := left(coalesce(nullif(trim(v_sale->>'vendeur'),''),'Vendeur'),80);
    v_line_count := case when jsonb_typeof(v_sale->'lignes')='array' then jsonb_array_length(v_sale->'lignes') else 1 end;
    begin v_quantity := greatest(coalesce((v_sale->>'quantite')::integer,0),0);
    exception when others then v_quantity := 0; end;
    v_amount := coalesce(v_sale->>'montant','0');
    v_currency := coalesce(nullif(v_sale->>'monnaie',''),'USD');
    v_body := left(v_line_count::text||' référence(s) · '||v_quantity::text||' unité(s) · '||v_amount||' '||v_currency,500);
    insert into public.boutique_notifications(boutique_id,recipient_id,message_id,event_key,title,body)
    select new.boutique_id,bm.user_id,null,v_event_key,left('Nouvelle vente · '||v_seller,120),v_body
    from public.boutique_members bm where bm.boutique_id=new.boutique_id
    on conflict(recipient_id,event_key) where event_key is not null do nothing;
  end loop;
  return new;
end;
$$;
revoke all on function private.notify_new_sales_from_snapshot() from public,anon,authenticated;
grant execute on function private.notify_new_sales_from_snapshot() to postgres,service_role;
drop trigger if exists trigger_notify_boutique_members_new_sale on public.boutique_snapshots;
create trigger trigger_notify_boutique_members_new_sale
after update of data on public.boutique_snapshots
for each row execute function private.notify_new_sales_from_snapshot();

-- Realtime subscriptions used by the Flutter client.
do $$
declare t text;
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    foreach t in array array['boutique_snapshots','boutique_messages','boutique_message_reads','boutique_notifications']
    loop
      if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
        execute format('alter publication supabase_realtime add table public.%I',t);
      end if;
    end loop;
  end if;
end $$;
