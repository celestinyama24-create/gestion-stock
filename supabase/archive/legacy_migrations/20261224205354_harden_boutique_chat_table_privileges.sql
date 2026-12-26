begin;

revoke all privileges on table public.boutique_messages from anon, authenticated;
grant select, insert on table public.boutique_messages to authenticated;

revoke all privileges on table public.boutique_notifications from anon, authenticated;
revoke update (is_read) on table public.boutique_notifications from authenticated;
grant select on table public.boutique_notifications to authenticated;
grant update (is_read) on table public.boutique_notifications to authenticated;

commit;
