-- Customer-safe payment and fulfilment visibility. Apply after 019_checkout_currency_integrity.sql.
begin;
create or replace function get_customer_order(requested_order_number text, order_token_hash text)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare order_record orders; result jsonb;
begin
 select o.* into order_record from orders o join order_access_tokens oat on oat.order_id=o.id
 where o.order_number=requested_order_number and oat.token_hash=order_token_hash and oat.revoked_at is null and oat.expires_at>now();
 if not found then raise exception 'Order is unavailable or access token is invalid' using errcode='P0001'; end if;
 update order_access_tokens set last_used_at=now() where order_id=order_record.id;
 select jsonb_build_object(
   'id',order_record.id,'orderNumber',order_record.order_number,'status',order_record.status,
   'currency',trim(order_record.currency),'subtotalMinor',order_record.subtotal_minor,
   'deliveryMinor',order_record.delivery_minor,'discountMinor',order_record.discount_minor,
   'totalMinor',order_record.total_minor,'placedAt',order_record.placed_at,'updatedAt',order_record.updated_at,
   'deliveryMethod',(select jsonb_build_object('code',dm.code,'name',dm.name,'description',dm.description) from delivery_methods dm where dm.id=order_record.delivery_method_id),
   'payment',(select jsonb_build_object('status',p.status,'paidAt',p.paid_at) from payments p where p.order_id=order_record.id order by p.created_at desc,p.id desc limit 1),
   'shipment',(select jsonb_build_object('carrier',s.carrier,'trackingNumber',s.tracking_number,'status',s.status,'shippedAt',s.shipped_at,'deliveredAt',s.delivered_at) from shipments s where s.order_id=order_record.id order by s.created_at desc,s.id desc limit 1),
   'items',coalesce((select jsonb_agg(jsonb_build_object('sku',oi.sku_snapshot,'name',oi.name_snapshot,'quantity',oi.quantity,'unitAmountMinor',oi.unit_price_minor,'lineAmountMinor',oi.line_total_minor) order by oi.created_at,oi.id) from order_items oi where oi.order_id=order_record.id),'[]'::jsonb)
 ) into result;
 return result;
end;
$$;
update deployment_metadata set schema_version=20,updated_at=now() where singleton=true;
comment on function get_customer_order is 'Returns customer-safe order, payment and fulfilment facts only after private token authentication; excludes contact, address, payload and internal-note data.';
commit;
