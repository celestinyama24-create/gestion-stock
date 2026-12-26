CREATE OR REPLACE FUNCTION public.notify_new_sales_from_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_new_sales jsonb;
  v_old_sales jsonb;
begin
  v_new_sales := case
    when jsonb_typeof(new.data->'ventes') = 'array' then new.data->'ventes'
    else '[]'::jsonb
  end;
  v_old_sales := case
    when jsonb_typeof(old.data->'ventes') = 'array' then old.data->'ventes'
    else '[]'::jsonb
  end;

  for v_sale in
    select item.value
    from jsonb_array_elements(v_new_sales) as item(value)
  loop
    v_event_key := nullif(v_sale->>'id', '');
    if v_event_key is null or length(v_event_key) > 120 then
      continue;
    end if;

    -- Une vente annulée avant sa première synchronisation ne doit pas
    -- générer une notification de nouvelle vente.
    if lower(coalesce(v_sale->>'annulee', 'false')) = 'true' then
      continue;
    end if;

    if exists (
      select 1
      from jsonb_array_elements(v_old_sales) as previous(value)
      where previous.value->>'id' = v_event_key
    ) then
      continue;
    end if;

    begin
      v_sale_date := nullif(v_sale->>'date', '')::timestamptz;
    exception when others then
      v_sale_date := null;
    end;
    if v_sale_date is null then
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
$function$;
