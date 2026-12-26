revoke all on function public.notify_boutique_sale(uuid, text, text, text) from public, anon;
grant execute on function public.notify_boutique_sale(uuid, text, text, text) to authenticated;
