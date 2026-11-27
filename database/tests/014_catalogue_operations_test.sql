\set ON_ERROR_STOP on
begin;
insert into staff_profiles(auth_subject,full_name,role) values
 ('auth-catalogue-ops-owner','Catalogue Owner','owner'),('auth-catalogue-ops-manager','Catalogue Manager','catalogue_manager'),('auth-catalogue-ops-orders','Order Manager','order_manager');
insert into product_categories(slug,name) values('catalogue-ops','Catalogue Operations');
insert into products(sku,slug,name,product_kind,category_id,short_description,description,axle_position,width_mm,height_mm,thickness_mm,publication_status,owner_verified_at,owner_verified_by)
select 'OPS-1','ops-1','Operations Brake Pad','brake_pad',id,'Description','Full description','front',120,55,16,'approved',now(),'Catalogue Owner' from product_categories where slug='catalogue-ops';
do $$
declare product_record products; oem product_oem_references; fitment product_fitments; price product_prices; stock inventory; image product_images; rejected boolean;
begin
 select * into product_record from products where sku='OPS-1';
 perform set_config('app.auth_subject','auth-catalogue-ops-manager',true);
 oem:=admin_save_oem_reference(product_record.id,null,'04465-0e010','Toyota','Owner catalogue source supplied');
 if oem.reference<>'04465-0E010' then raise exception 'OEM reference was not normalized'; end if;
 select * into product_record from products where id=product_record.id;
 if product_record.publication_status<>'review' or product_record.owner_verified_at is not null then raise exception 'Evidence change did not withdraw approval'; end if;
 fitment:=admin_save_fitment(product_record.id,null,'Toyota','Camry',2012,2017,'2.5L',null,'Sedan','front',null,'Owner catalogue page 12',false,'Fitment transcribed from owner catalogue');
 if fitment.owner_verified_at is not null then raise exception 'Unverified fitment was marked verified'; end if;
 rejected:=false;
 begin
  perform admin_save_fitment(product_record.id,fitment.id,'Toyota','Camry',2012,2017,'2.5L',null,'Sedan','front',null,'Owner catalogue page 12',true,'Attempted manager verification');
 exception when insufficient_privilege then rejected:=true;
 end;
 if not rejected then raise exception 'Catalogue manager owner-verified a fitment'; end if;
 perform set_config('app.auth_subject','auth-catalogue-ops-owner',true);
 fitment:=admin_save_fitment(product_record.id,fitment.id,'Toyota','Camry',2012,2017,'2.5L',null,'Sedan','front',null,'Owner catalogue page 12',true,'Owner confirmed catalogue fitment');
 if fitment.owner_verified_at is null then raise exception 'Owner verification was not recorded'; end if;
 price:=admin_set_product_price(product_record.id,'NGN',125000,now(),'Owner approved current selling price');
 if price.approved_by<>'Catalogue Owner' or price.amount_minor<>125000 then raise exception 'Approved price was not recorded'; end if;
 image:=admin_register_product_image(product_record.id,null,'products/ops-1/main.webp','FIAA OPS-1 brake pad','primary',1200,900,'image/webp',repeat('a',64),0,true,'Owner approved genuine product image');
 if image.owner_verified_at is null then raise exception 'Image owner verification was not recorded'; end if;
 perform set_config('app.auth_subject','auth-catalogue-ops-orders',true);
 stock:=admin_set_inventory(product_record.id,'MAIN','Main warehouse',8,2,'Physical stock count completed');
 if stock.quantity_on_hand<>8 or stock.reorder_level<>2 then raise exception 'Inventory was not recorded'; end if;
 if not exists(select 1 from audit_log where entity_id=product_record.id::text and action='fitment_change' and after_data->>'reason'='Owner confirmed catalogue fitment') then raise exception 'Evidence reason was not audited'; end if;
end;
$$;
rollback;
