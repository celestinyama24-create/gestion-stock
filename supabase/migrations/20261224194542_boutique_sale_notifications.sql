alter table public.boutique_notifications
  add column if not exists event_key text;

create unique index if not exists boutique_notifications_recipient_event_key_uidx
  on public.boutique_notifications (recipient_id, event_key)
  where event_key is not null;

create or replace function public.notify_boutique_sale(
  p_boutique_id uuid,
  p_event_key text,
  p_title text,
  p_body text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  if p_event_key is null or length(trim(p_event_key)) = 0 or length(p_event_key) > 120 then
    raise exception 'Invalid event key';
  end if;
  if p_title is null or length(trim(p_title)) = 0 or length(p_title) > 120 then
    raise exception 'Invalid notification title';
  end if;
  if p_body is null or length(trim(p_body)) = 0 or length(p_body) > 500 then
    raise exception 'Invalid notification body';
  end if;

  select role into v_role
  from public.boutique_members
  where boutique_id = p_boutique_id and user_id = v_user_id;

  if v_role is null or v_role not in ('owner', 'admin', 'editor') then
    raise exception 'Not allowed to record a sale notification';
  end if;

  insert into public.boutique_notifications (
    boutique_id, recipient_id, message_id, event_key, title, body
  )
  select p_boutique_id, bm.user_id, null, p_event_key, trim(p_title), trim(p_body)
  from public.boutique_members bm
  where bm.boutique_id = p_boutique_id
  on conflict (recipient_id, event_key) where event_key is not null do nothing;
end;
$$;

revoke all on function public.notify_boutique_sale(uuid, text, text, text) from public;
grant execute on function public.notify_boutique_sale(uuid, text, text, text) to authenticated;
