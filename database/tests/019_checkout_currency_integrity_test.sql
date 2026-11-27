\set ON_ERROR_STOP on
begin;
insert into product_categories(slug,name) values('currency-test','Currency Test');
insert into inventory_locations(code,name) values('CUR-WH','Currency Warehouse');
insert into products(sku,slug,name,product_kind,category_id,short_description,description,axle_position)
select code,lower(code),code||' Accessory','accessory',c.id,'Verified accessory','Verified accessory description','not_applicable'
from product_categories c cross join (values('CUR-NGN'),('CUR-USD')) v(code) where c.slug='currency-test';
insert into product_prices(product_id,currency,amount_minor,approved_at,approved_by)
select id,case sku when 'CUR-NGN' then 'NGN' else 'USD' end,10000,now(),'schema-test' from products where sku like 'CUR-%';
insert into product_images(product_id,storage_key,alt_text,image_role,width_px,height_px,mime_type,checksum_sha256,owner_verified_at)
select id,'tests/'||lower(sku)||'.webp',sku||' genuine image','primary',100,100,'image/webp',repeat(case sku when 'CUR-NGN' then 'a' else 'b' end,64),now() from products where sku like 'CUR-%';
insert into inventory(product_id,location_id,quantity_on_hand) select p.id,l.id,5 from products p cross join inventory_locations l where p.sku like 'CUR-%' and l.code='CUR-WH';
update products set publication_status='published',owner_verified_at=now(),owner_verified_by='schema-test',published_at=now() where sku like 'CUR-%';
insert into carts(id,anonymous_token_hash,expires_at) values('10000000-0000-4000-8000-000000000001','currency-token',now()+interval '1 day');
insert into cart_items(cart_id,product_id,quantity) select '10000000-0000-4000-8000-000000000001',id,1 from products where sku='CUR-NGN';
do $$
declare rejected boolean:=false; customer_id uuid; method_id uuid;
begin
 begin
  insert into cart_items(cart_id,product_id,quantity) select '10000000-0000-4000-8000-000000000001',id,1 from products where sku='CUR-USD';
 exception when raise_exception then rejected:=true;
 end;
 if not rejected then raise exception 'Mixed-currency cart was accepted'; end if;
 insert into customers(full_name,phone_e164) values('Currency Customer','+2348012345678') returning id into customer_id;
 insert into delivery_methods(code,name,fee_minor,currency,requires_address) values('currency-usd','Currency USD',100,'USD',false) returning id into method_id;
 rejected:=false;
 begin
  insert into orders(customer_id,delivery_method_id,source_cart_id,checkout_idempotency_key,currency,subtotal_minor,delivery_minor,total_minor)
  values(customer_id,method_id,'10000000-0000-4000-8000-000000000001','currency-checkout-key-00000001','USD',10000,100,10100);
 exception when raise_exception then rejected:=true;
 end;
 if not rejected then raise exception 'Delivery currency mismatch was accepted'; end if;
 if (application_readiness(19)->>'ready')<>'true' then raise exception 'Migration readiness version was not advanced'; end if;
end;
$$;
rollback;
