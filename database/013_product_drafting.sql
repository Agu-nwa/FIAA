-- Governed product draft creation and revision. Apply after 012_shipment_governance.sql.
begin;

create or replace function admin_save_product(
  requested_product_id uuid,
  requested_sku text,
  requested_slug text,
  requested_name text,
  requested_product_kind text,
  requested_category_slug text,
  requested_short_description text,
  requested_description text,
  requested_axle_position text,
  requested_width_mm numeric,
  requested_height_mm numeric,
  requested_thickness_mm numeric,
  requested_warranty_text text,
  change_reason text
)
returns products
language plpgsql security definer
set search_path = public, pg_temp as $$
declare
  staff staff_profiles := require_staff_role(array['owner','catalogue_manager']);
  category_record product_categories;
  product_record products;
  previous_status text;
begin
  if nullif(trim(change_reason),'') is null then
    raise exception 'A reason is required for catalogue changes' using errcode='22023';
  end if;
  if nullif(trim(requested_sku),'') is null or nullif(trim(requested_name),'') is null then
    raise exception 'SKU and product name are required' using errcode='22023';
  end if;
  if requested_slug is null or requested_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' then
    raise exception 'A valid product slug is required' using errcode='22023';
  end if;
  if requested_product_kind not in ('brake_pad','brake_shoe','fitting_kit','accessory') then
    raise exception 'Unsupported product kind' using errcode='22023';
  end if;
  if requested_axle_position is not null and requested_axle_position not in ('front','rear','front_or_rear','not_applicable') then
    raise exception 'Unsupported axle position' using errcode='22023';
  end if;

  select * into category_record from product_categories
  where slug=requested_category_slug and is_active=true;
  if not found then raise exception 'Active product category not found' using errcode='P0001'; end if;

  if requested_product_id is null then
    insert into products(
      sku,slug,name,product_kind,category_id,short_description,description,axle_position,
      width_mm,height_mm,thickness_mm,warranty_text,publication_status
    ) values (
      upper(trim(requested_sku)),requested_slug,trim(requested_name),requested_product_kind,category_record.id,
      nullif(trim(requested_short_description),''),nullif(trim(requested_description),''),requested_axle_position,
      requested_width_mm,requested_height_mm,requested_thickness_mm,nullif(trim(requested_warranty_text),''),'draft'
    ) returning * into product_record;
    previous_status := null;
  else
    select * into product_record from products where id=requested_product_id for update;
    if not found then raise exception 'Product not found' using errcode='P0001'; end if;
    if product_record.publication_status='archived' then
      raise exception 'Archived products must be restored to draft before editing' using errcode='P0001';
    end if;
    previous_status := product_record.publication_status;
    update products set
      sku=upper(trim(requested_sku)), slug=requested_slug, name=trim(requested_name),
      product_kind=requested_product_kind, category_id=category_record.id,
      short_description=nullif(trim(requested_short_description),''),
      description=nullif(trim(requested_description),''), axle_position=requested_axle_position,
      width_mm=requested_width_mm, height_mm=requested_height_mm, thickness_mm=requested_thickness_mm,
      warranty_text=nullif(trim(requested_warranty_text),''),
      publication_status=case when publication_status in ('approved','published') then 'review' else publication_status end,
      owner_verified_at=null, owner_verified_by=null,
      published_at=case when publication_status='published' then null else published_at end
    where id=requested_product_id returning * into product_record;
  end if;

  insert into audit_log(staff_id,entity_type,entity_id,action,before_data,after_data)
  values (
    staff.id,'products',product_record.id::text,'draft_save',
    case when previous_status is null then null else jsonb_build_object('status',previous_status) end,
    jsonb_build_object('status',product_record.publication_status,'reason',trim(change_reason))
  );
  return product_record;
end;
$$;

revoke all on function admin_save_product(uuid,text,text,text,text,text,text,text,text,numeric,numeric,numeric,text,text) from public;
grant execute on function admin_save_product(uuid,text,text,text,text,text,text,text,text,numeric,numeric,numeric,text,text) to fiaa_admin;

comment on function admin_save_product is
'Creates or revises staff-governed product drafts and automatically withdraws changed approved/published facts for renewed owner review.';

commit;
