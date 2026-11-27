-- Governed catalogue evidence, pricing and stock operations. Apply after 013_product_drafting.sql.
begin;

create or replace function withdraw_product_for_review(requested_product_id uuid, staff staff_profiles, reason text, action_name text)
returns products
language plpgsql security definer
set search_path=public,pg_temp as $$
declare product_record products;
begin
  if nullif(trim(reason),'') is null then raise exception 'A change reason is required' using errcode='22023'; end if;
  update products set
    publication_status=case when publication_status in ('approved','published') then 'review' else publication_status end,
    owner_verified_at=null, owner_verified_by=null,
    published_at=case when publication_status='published' then null else published_at end
  where id=requested_product_id and publication_status<>'archived'
  returning * into product_record;
  if not found then raise exception 'Active product not found' using errcode='P0001'; end if;
  insert into audit_log(staff_id,entity_type,entity_id,action,after_data)
  values(staff.id,'products',requested_product_id::text,action_name,jsonb_build_object('reason',trim(reason)));
  return product_record;
end;
$$;

create or replace function admin_save_oem_reference(requested_product_id uuid, requested_reference_id uuid, requested_reference text, requested_manufacturer text, change_reason text)
returns product_oem_references
language plpgsql security definer set search_path=public,pg_temp as $$
declare staff staff_profiles:=require_staff_role(array['owner','catalogue_manager']); record_value product_oem_references;
begin
  if nullif(trim(requested_reference),'') is null then raise exception 'OEM reference is required' using errcode='22023'; end if;
  perform withdraw_product_for_review(requested_product_id,staff,change_reason,'oem_reference_change');
  if requested_reference_id is null then
    insert into product_oem_references(product_id,reference,manufacturer)
    values(requested_product_id,upper(trim(requested_reference)),nullif(trim(requested_manufacturer),'')) returning * into record_value;
  else
    update product_oem_references set reference=upper(trim(requested_reference)),manufacturer=nullif(trim(requested_manufacturer),'')
    where id=requested_reference_id and product_id=requested_product_id returning * into record_value;
    if not found then raise exception 'OEM reference not found' using errcode='P0001'; end if;
  end if;
  return record_value;
end;
$$;

create or replace function admin_save_fitment(
  requested_product_id uuid, requested_fitment_id uuid, requested_make text, requested_model text,
  requested_year_from integer, requested_year_to integer, requested_engine text, requested_trim text,
  requested_body_style text, requested_axle_position text, requested_notes text, requested_source_reference text,
  requested_owner_verified boolean, change_reason text
)
returns product_fitments
language plpgsql security definer set search_path=public,pg_temp as $$
declare staff staff_profiles; make_record vehicle_makes; model_record vehicle_models; record_value product_fitments;
begin
  staff:=case when requested_owner_verified then require_staff_role(array['owner']) else require_staff_role(array['owner','catalogue_manager']) end;
  if nullif(trim(requested_make),'') is null or nullif(trim(requested_model),'') is null or nullif(trim(requested_source_reference),'') is null then
    raise exception 'Make, model and source reference are required' using errcode='22023';
  end if;
  if requested_year_from is not null and requested_year_to is not null and requested_year_to<requested_year_from then raise exception 'Invalid fitment year range' using errcode='22023'; end if;
  perform withdraw_product_for_review(requested_product_id,staff,change_reason,'fitment_change');
  insert into vehicle_makes(name,slug) values(trim(requested_make),regexp_replace(lower(trim(requested_make)),'[^a-z0-9]+','-','g'))
  on conflict(name) do update set name=excluded.name returning * into make_record;
  insert into vehicle_models(make_id,name,slug) values(make_record.id,trim(requested_model),regexp_replace(lower(trim(requested_model)),'[^a-z0-9]+','-','g'))
  on conflict(make_id,name) do update set name=excluded.name returning * into model_record;
  if requested_fitment_id is null then
    insert into product_fitments(product_id,model_id,year_from,year_to,engine,trim,body_style,axle_position,notes,source_reference,owner_verified_at)
    values(requested_product_id,model_record.id,requested_year_from,requested_year_to,nullif(trim(requested_engine),''),nullif(trim(requested_trim),''),nullif(trim(requested_body_style),''),requested_axle_position,nullif(trim(requested_notes),''),trim(requested_source_reference),case when requested_owner_verified then now() end)
    returning * into record_value;
  else
    update product_fitments set model_id=model_record.id,year_from=requested_year_from,year_to=requested_year_to,
      engine=nullif(trim(requested_engine),''),trim=nullif(trim(requested_trim),''),body_style=nullif(trim(requested_body_style),''),
      axle_position=requested_axle_position,notes=nullif(trim(requested_notes),''),source_reference=trim(requested_source_reference),
      owner_verified_at=case when requested_owner_verified then now() end
    where id=requested_fitment_id and product_id=requested_product_id returning * into record_value;
    if not found then raise exception 'Fitment not found' using errcode='P0001'; end if;
  end if;
  return record_value;
end;
$$;

create or replace function admin_set_product_price(requested_product_id uuid, requested_currency char(3), requested_amount_minor bigint, requested_valid_from timestamptz, change_reason text)
returns product_prices
language plpgsql security definer set search_path=public,pg_temp as $$
declare staff staff_profiles:=require_staff_role(array['owner']); record_value product_prices; effective_at timestamptz:=coalesce(requested_valid_from,now());
begin
  if requested_currency !~ '^[A-Z]{3}$' or requested_amount_minor<0 then raise exception 'Valid currency and non-negative amount are required' using errcode='22023'; end if;
  perform withdraw_product_for_review(requested_product_id,staff,change_reason,'price_change');
  update product_prices set valid_until=effective_at where product_id=requested_product_id and currency=requested_currency and valid_until is null;
  insert into product_prices(product_id,currency,amount_minor,valid_from,approved_at,approved_by)
  values(requested_product_id,requested_currency,requested_amount_minor,effective_at,now(),staff.full_name) returning * into record_value;
  return record_value;
end;
$$;

create or replace function admin_set_inventory(requested_product_id uuid, requested_location_code text, requested_location_name text, requested_quantity_on_hand integer, requested_reorder_level integer, change_reason text)
returns inventory
language plpgsql security definer set search_path=public,pg_temp as $$
declare staff staff_profiles:=require_staff_role(array['owner','order_manager']); location_record inventory_locations; record_value inventory;
begin
  if nullif(trim(requested_location_code),'') is null or nullif(trim(requested_location_name),'') is null or requested_quantity_on_hand<0 or requested_reorder_level<0 then
    raise exception 'Valid location and quantities are required' using errcode='22023';
  end if;
  perform withdraw_product_for_review(requested_product_id,staff,change_reason,'inventory_change');
  insert into inventory_locations(code,name) values(upper(trim(requested_location_code)),trim(requested_location_name))
  on conflict(code) do update set name=excluded.name returning * into location_record;
  insert into inventory(product_id,location_id,quantity_on_hand,reorder_level)
  values(requested_product_id,location_record.id,requested_quantity_on_hand,requested_reorder_level)
  on conflict(product_id,location_id) do update set quantity_on_hand=excluded.quantity_on_hand,reorder_level=excluded.reorder_level
  returning * into record_value;
  return record_value;
end;
$$;

create or replace function admin_register_product_image(
  requested_product_id uuid, requested_image_id uuid, requested_storage_key text, requested_alt_text text,
  requested_image_role text, requested_width_px integer, requested_height_px integer, requested_mime_type text,
  requested_checksum_sha256 text, requested_position integer, requested_owner_verified boolean, change_reason text
)
returns product_images
language plpgsql security definer set search_path=public,pg_temp as $$
declare staff staff_profiles; record_value product_images;
begin
  staff:=case when requested_owner_verified then require_staff_role(array['owner']) else require_staff_role(array['owner','catalogue_manager']) end;
  if nullif(trim(requested_storage_key),'') is null or nullif(trim(requested_alt_text),'') is null then raise exception 'Storage key and alt text are required' using errcode='22023'; end if;
  if requested_checksum_sha256 is null or requested_checksum_sha256 !~ '^[a-f0-9]{64}$' then raise exception 'A SHA-256 checksum is required' using errcode='22023'; end if;
  perform withdraw_product_for_review(requested_product_id,staff,change_reason,'image_change');
  if requested_image_id is null then
    insert into product_images(product_id,storage_key,alt_text,image_role,width_px,height_px,mime_type,checksum_sha256,position,owner_verified_at)
    values(requested_product_id,trim(requested_storage_key),trim(requested_alt_text),requested_image_role,requested_width_px,requested_height_px,requested_mime_type,requested_checksum_sha256,requested_position,case when requested_owner_verified then now() end)
    returning * into record_value;
  else
    update product_images set storage_key=trim(requested_storage_key),alt_text=trim(requested_alt_text),image_role=requested_image_role,
      width_px=requested_width_px,height_px=requested_height_px,mime_type=requested_mime_type,checksum_sha256=requested_checksum_sha256,
      position=requested_position,owner_verified_at=case when requested_owner_verified then now() end
    where id=requested_image_id and product_id=requested_product_id returning * into record_value;
    if not found then raise exception 'Product image not found' using errcode='P0001'; end if;
  end if;
  return record_value;
end;
$$;

revoke all on function withdraw_product_for_review(uuid,staff_profiles,text,text) from public;
revoke all on function admin_save_oem_reference(uuid,uuid,text,text,text) from public;
revoke all on function admin_save_fitment(uuid,uuid,text,text,integer,integer,text,text,text,text,text,text,boolean,text) from public;
revoke all on function admin_set_product_price(uuid,char,bigint,timestamptz,text) from public;
revoke all on function admin_set_inventory(uuid,text,text,integer,integer,text) from public;
revoke all on function admin_register_product_image(uuid,uuid,text,text,text,integer,integer,text,text,integer,boolean,text) from public;
grant execute on function admin_save_oem_reference(uuid,uuid,text,text,text), admin_save_fitment(uuid,uuid,text,text,integer,integer,text,text,text,text,text,text,boolean,text), admin_set_product_price(uuid,char,bigint,timestamptz,text), admin_set_inventory(uuid,text,text,integer,integer,text), admin_register_product_image(uuid,uuid,text,text,text,integer,integer,text,text,integer,boolean,text) to fiaa_admin;

commit;
