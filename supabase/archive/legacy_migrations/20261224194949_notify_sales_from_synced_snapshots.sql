create or replace function public.notify_new_sales_from_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sale jsonb;
  v_event_key text;
  v_sale_date timestamptz;
  v_seller text;
  v_line_count integer;
  v_quantity integer;
  v_amount text;
  v_currency text;
  v_body text;
begin
  for v_sale in
    select item.value
    from jsonb_array_elements(coalesce(new.data->'ventes', '[]'::jsonb)) as item(value)
  loop
    v_event_key := nullif(v_sale->>'id', '');
    if v_event_key is null or length(v_event_key) > 120 then
      continue;
    end if;

    if exists (
      select 1
      from jsonb_array_elements(coalesce(old.data->'ventes', '[]'::jsonb)) as previous(value)
      where previous.value->>'id' = v_event_key
    ) then
      continue;
    end if;

    begin
      v_sale_date := nullif(v_sale->>'date', '')::timestamptz;
    exception when others then
      v_sale_date := null;
    end;
    if v_sale_date is null or v_sale_date <= old.updated_at then
      continue;
    end if;

    v_seller := left(coalesce(nullif(trim(v_sale->>'vendeur'), ''), 'Vendeur'), 80);
    v_line_count := case
      when jsonb_typeof(v_sale->'lignes') = 'array'
        then jsonb_array_length(v_sale->'lignes')
      else 1
    end;
    begin
      v_quantity := greatest(coalesce((v_sale->>'quantite')::integer, 0), 0);
    exception when others then
      v_quantity := 0;
    end;
    v_amount := coalesce(v_sale->>'montant', '0');
    v_currency := coalesce(nullif(v_sale->>'monnaie', ''), 'USD');
    v_body := left(
      v_line_count::text || ' référence(s) · ' ||
      v_quantity::text || ' unité(s) · ' || v_amount || ' ' || v_currency,
      500
    );

    insert into public.boutique_notifications (
      boutique_id, recipient_id, message_id, event_key, title, body
    )
    select
      new.boutique_id,
      member.user_id,
      null,
      v_event_key,
      left('Nouvelle vente · ' || v_seller, 120),
      v_body
    from public.boutique_members as member
    where member.boutique_id = new.boutique_id
    on conflict (recipient_id, event_key) where event_key is not null do nothing;
  end loop;

  return new;
end;
$$;

drop trigger if exists trigger_notify_boutique_members_new_sale on public.boutique_snapshots;
create trigger trigger_notify_boutique_members_new_sale
after update of data on public.boutique_snapshots
for each row
execute function public.notify_new_sales_from_snapshot();
