\set ON_ERROR_STOP on
begin;
insert into product_categories(slug,name) values('customer-status-test','Customer Status Test');
insert into inventory_locations(code,name) values('STATUS-WH','Status Warehouse');
insert into products(sku,slug,name,product_kind,category_id,short_description,description,axle_position)
select 'STATUS-1','status-1','Status Accessory','accessory',id,'Verified accessory','Verified accessory description','not_applicable' from product_categories where slug='customer-status-test';
insert into product_prices(product_id,currency,amount_minor,approved_at,approved_by) select id,'NGN',10000,now(),'schema-test' from products where sku='STATUS-1';
insert into product_images(product_id,storage_key,alt_text,image_role,width_px,height_px,mime_type,checksum_sha256,owner_verified_at) select id,'tests/status-1.webp','Status accessory genuine image','primary',100,100,'image/webp',repeat('c',64),now() from products where sku='STATUS-1';
insert into inventory(product_id,location_id,quantity_on_hand) select p.id,l.id,5 from products p cross join inventory_locations l where p.sku='STATUS-1' and l.code='STATUS-WH';
update products set publication_status='published',owner_verified_at=now(),owner_verified_by='schema-test',published_at=now() where sku='STATUS-1';
insert into carts(id,anonymous_token_hash,expires_at) values('20000000-0000-4000-8000-000000000001','status-cart-token',now()+interval '1 day');
insert into cart_items(cart_id,product_id,quantity) select '20000000-0000-4000-8000-000000000001',id,1 from products where sku='STATUS-1';
insert into customers(id,full_name,phone_e164,email) values('20000000-0000-4000-8000-000000000002','Private Customer','+2348012345678','private@example.com');
insert into delivery_methods(id,code,name,description,fee_minor,currency,requires_address) values('20000000-0000-4000-8000-000000000003','pickup-status','Pickup point','Collect from the approved location',0,'NGN',false);
insert into orders(id,customer_id,delivery_method_id,source_cart_id,checkout_idempotency_key,status,currency,subtotal_minor,delivery_minor,total_minor,internal_note,placed_at)
values('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','customer-status-checkout-0001','shipped','NGN',10000,0,10000,'Never expose this note',now());
insert into order_items(order_id,product_id,sku_snapshot,name_snapshot,unit_price_minor,quantity,line_total_minor) select '20000000-0000-4000-8000-000000000004',id,sku,name,10000,1,10000 from products where sku='STATUS-1';
insert into order_access_tokens(order_id,token_hash,expires_at) values('20000000-0000-4000-8000-000000000004',repeat('d',64),now()+interval '30 days');
insert into payments(order_id,provider,provider_reference,status,amount_minor,currency,idempotency_key,provider_payload,paid_at) values('20000000-0000-4000-8000-000000000004','provider','private-provider-reference','successful',10000,'NGN','customer-status-payment-0001','{"secret":"never expose"}',now());
insert into shipments(order_id,carrier,tracking_number,status,shipped_at) values('20000000-0000-4000-8000-000000000004','DHL','TRACK-STATUS-1','in_transit',now());
do $$
declare value jsonb;
begin
 value:=get_customer_order((select order_number from orders where id='20000000-0000-4000-8000-000000000004'),repeat('d',64));
 if value->'payment'->>'status'<>'successful' or value->'shipment'->>'trackingNumber'<>'TRACK-STATUS-1' or value->'deliveryMethod'->>'code'<>'pickup-status' then raise exception 'Customer fulfilment projection is incomplete: %',value; end if;
 if value::text like '%private@example.com%' or value::text like '%Never expose%' or value::text like '%private-provider-reference%' or value::text like '%secret%' then raise exception 'Private order data leaked: %',value; end if;
 if (application_readiness(20)->>'ready')<>'true' then raise exception 'Migration readiness version was not advanced'; end if;
end;
$$;
rollback;
