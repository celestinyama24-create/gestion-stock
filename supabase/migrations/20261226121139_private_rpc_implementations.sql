-- Keep privileged RPC implementations outside the exposed public schema.
-- Public PostgREST endpoints become SECURITY INVOKER wrappers; the private
-- implementations retain explicit auth.uid() and role checks.

alter function public.create_boutique(text) set schema private;
alter function public.inviter_membre_boutique(uuid,text,text) set schema private;
alter function public.lister_membres_boutique(uuid) set schema private;
alter function public.modifier_role_membre_boutique(uuid,uuid,text) set schema private;
alter function public.retirer_membre_boutique(uuid,uuid) set schema private;
alter function public.write_boutique_snapshot(uuid,jsonb,bigint) set schema private;

create or replace function public.create_boutique(p_name text)
returns uuid
language sql
security invoker
set search_path = ''
as $$ select private.create_boutique(p_name) $$;

create or replace function public.inviter_membre_boutique(
  p_boutique_id uuid, p_email text, p_role text
)
returns void
language sql
security invoker
set search_path = ''
as $$ select private.inviter_membre_boutique(p_boutique_id, p_email, p_role) $$;

create or replace function public.lister_membres_boutique(p_boutique_id uuid)
returns table(user_id uuid, email text, role text, created_at timestamptz)
language sql
security invoker
set search_path = ''
as $$ select * from private.lister_membres_boutique(p_boutique_id) $$;

create or replace function public.modifier_role_membre_boutique(
  p_boutique_id uuid, p_user_id uuid, p_role text
)
returns void
language sql
security invoker
set search_path = ''
as $$ select private.modifier_role_membre_boutique(p_boutique_id, p_user_id, p_role) $$;

create or replace function public.retirer_membre_boutique(
  p_boutique_id uuid, p_user_id uuid
)
returns void
language sql
security invoker
set search_path = ''
as $$ select private.retirer_membre_boutique(p_boutique_id, p_user_id) $$;

create or replace function public.write_boutique_snapshot(
  p_boutique_id uuid, p_data jsonb, p_expected_version bigint
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.write_boutique_snapshot(p_boutique_id, p_data, p_expected_version) $$;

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
