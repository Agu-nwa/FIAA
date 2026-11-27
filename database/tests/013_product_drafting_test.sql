\set ON_ERROR_STOP on

begin;

insert into staff_profiles(auth_subject,full_name,role)
values ('auth-product-editor','Product Editor','catalogue_manager'),
       ('auth-product-support','Product Support','support');
insert into product_categories(slug,name) values ('draft-test','Draft Test');

do $$
declare
  product_record products;
  rejected boolean;
  reason_count integer;
begin
  if not has_function_privilege('fiaa_admin','admin_save_product(uuid,text,text,text,text,text,text,text,text,numeric,numeric,numeric,text,text)','execute') then
    raise exception 'Administration role cannot save product drafts';
  end if;
  if has_function_privilege('public','admin_save_product(uuid,text,text,text,text,text,text,text,text,numeric,numeric,numeric,text,text)','execute') then
    raise exception 'Public role can save product drafts';
  end if;

  perform set_config('app.auth_subject','auth-product-support',true);
  rejected := false;
  begin
    perform admin_save_product(null,'D-DRAFT','d-draft','Draft Pad','brake_pad','draft-test','Short','Full','front',120,55,16,null,'Support attempted editing');
  exception when insufficient_privilege then rejected := true;
  end;
  if not rejected then raise exception 'Support staff created a product draft'; end if;

  perform set_config('app.auth_subject','auth-product-editor',true);
  product_record := admin_save_product(null,'d-draft','d-draft','Draft Pad','brake_pad','draft-test','Short description','Full description','front',120,55,16,null,'Initial catalogue transcription');
  if product_record.publication_status<>'draft' or product_record.sku<>'D-DRAFT' then
    raise exception 'Product draft was not normalized and saved';
  end if;

  update products set publication_status='approved',owner_verified_at=now(),owner_verified_by='Owner' where id=product_record.id;
  product_record := admin_save_product(product_record.id,'D-DRAFT','d-draft','Revised Draft Pad','brake_pad','draft-test','Revised short description','Revised full description','front',121,55,16,null,'Corrected owner-supplied dimensions');
  if product_record.publication_status<>'review' or product_record.owner_verified_at is not null then
    raise exception 'Changed approved product did not return to unverified review';
  end if;

  select count(*) into reason_count from audit_log
  where entity_type='products' and entity_id=product_record.id::text and action='draft_save'
    and after_data->>'reason' in ('Initial catalogue transcription','Corrected owner-supplied dimensions');
  if reason_count<>2 then raise exception 'Product draft reasons were not audited'; end if;
end;
$$;

rollback;
