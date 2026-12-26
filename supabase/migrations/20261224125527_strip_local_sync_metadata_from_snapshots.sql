CREATE OR REPLACE FUNCTION public.write_boutique_snapshot(
  p_boutique_id uuid,
  p_data jsonb,
  p_expected_version bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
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
  set data = p_data
        - 'pin' - 'pinHash' - 'pinSalt' - 'pinInitial'
        - '_cloudBoutiqueId' - '_cloudVersion',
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
$function$;
