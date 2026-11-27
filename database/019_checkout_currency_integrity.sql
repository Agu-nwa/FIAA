-- Prevent mixed-currency carts and delivery/order totals. Apply after 018_search_accuracy.sql.
begin;
create or replace function enforce_cart_item_currency()
returns trigger language plpgsql set search_path=public,pg_temp as $$
declare new_currency char(3); existing_currency char(3);
begin
 select currency into new_currency from storefront_products where id=new.product_id;
 if not found then raise exception 'Product is not available for sale' using errcode='P0001'; end if;
 select sp.currency into existing_currency from cart_items ci join storefront_products sp on sp.id=ci.product_id
 where ci.cart_id=new.cart_id and ci.product_id<>new.product_id limit 1;
 if existing_currency is not null and existing_currency<>new_currency then
   raise exception 'All cart items must use the same currency' using errcode='P0001';
 end if;
 return new;
end;
$$;
create trigger cart_items_currency_guard before insert or update of product_id,cart_id on cart_items for each row execute function enforce_cart_item_currency();

create or replace function enforce_order_currency()
returns trigger language plpgsql set search_path=public,pg_temp as $$
declare cart_currency char(3); currency_count integer;
begin
 select min(sp.currency),count(distinct sp.currency) into cart_currency,currency_count
 from cart_items ci join storefront_products sp on sp.id=ci.product_id where ci.cart_id=new.source_cart_id;
 if currency_count<>1 or cart_currency<>new.currency then
   raise exception 'Order and delivery currency must match every cart item' using errcode='P0001';
 end if;
 return new;
end;
$$;
create trigger orders_currency_guard before insert on orders for each row execute function enforce_order_currency();

update deployment_metadata set schema_version=19,updated_at=now() where singleton=true;
comment on function enforce_cart_item_currency is 'Rejects mixed-currency cart lines before totals can be calculated.';
comment on function enforce_order_currency is 'Rejects checkout when the selected delivery currency differs from the cart currency.';
commit;
