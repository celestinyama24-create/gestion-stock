begin;

create or replace function public.notify_boutique_members_new_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_sender text;
  v_body text;
begin
  v_sender := coalesce(nullif(trim(new.sender_email), ''), 'Un membre');
  v_body := left(trim(new.content), 180);

  insert into public.boutique_notifications (
    boutique_id, recipient_id, message_id, title, body
  )
  select
    new.boutique_id,
    bm.user_id,
    new.id,
    'Nouveau message · ' || v_sender,
    v_body
  from public.boutique_members as bm
  where bm.boutique_id = new.boutique_id
    and bm.user_id <> new.user_id
  on conflict (recipient_id, message_id) do nothing;

  return new;
end;
$function$;

revoke all on function public.notify_boutique_members_new_message()
  from public, anon, authenticated;
grant execute on function public.notify_boutique_members_new_message()
  to postgres, service_role;

revoke all on function public.notify_new_sales_from_snapshot()
  from public, anon, authenticated;
grant execute on function public.notify_new_sales_from_snapshot()
  to postgres, service_role;

commit;
