\set ON_ERROR_STOP on
begin;
insert into product_categories(slug,name) values('search-accuracy','Search Accuracy');
insert into inventory_locations(code,name) values('SEARCH-WH','Search Warehouse');
insert into vehicle_makes(name,slug) values('Toyota','toyota');
insert into vehicle_models(make_id,name,slug) select id,'Camry','camry' from vehicle_makes where slug='toyota';
insert into products(sku,slug,name,product_kind,category_id,short_description,description,axle_position,width_mm,height_mm,thickness_mm)
select 'D-5468','search-d-5468','FIAA Front Brake Pad D-5468','brake_pad',id,'Verified brake pad','Verified full description','front',120,55,16 from product_categories where slug='search-accuracy';
insert into product_prices(product_id,currency,amount_minor,approved_at,approved_by) select id,'NGN',2500000,now(),'schema-test' from products where sku='D-5468';
insert into inventory(product_id,location_id,quantity_on_hand) select p.id,l.id,10 from products p cross join inventory_locations l where p.sku='D-5468' and l.code='SEARCH-WH';
insert into product_oem_references(product_id,reference,manufacturer) select id,'04465-33480','Toyota' from products where sku='D-5468';
insert into product_fitments(product_id,model_id,year_from,year_to,axle_position,source_reference,owner_verified_at)
select p.id,m.id,2018,2022,'front','first-test-source',now() from products p cross join vehicle_models m where p.sku='D-5468' and m.slug='camry';
insert into product_images(product_id,storage_key,alt_text,image_role,width_px,height_px,mime_type,checksum_sha256,owner_verified_at)
select id,'tests/search-d-5468.webp','Verified FIAA brake pad','primary',1200,900,'image/webp',repeat('a',64),now() from products where sku='D-5468';
insert into product_oem_references(product_id,reference,manufacturer)
select id,'04465-33481','Toyota' from products where sku='D-5468';
insert into vehicle_makes(name,slug) values('Honda','honda');
insert into vehicle_models(make_id,name,slug) select id,'Civic','civic' from vehicle_makes where slug='honda';
insert into product_fitments(product_id,model_id,year_from,year_to,axle_position,source_reference,owner_verified_at)
select p.id,m.id,2006,2011,'front','second-test-source',now() from products p cross join vehicle_models m where p.sku='D-5468' and m.slug='civic';
update products set publication_status='published',owner_verified_at=now(),owner_verified_by='schema-test',published_at=now() where sku='D-5468';
do $$
declare matches integer; score numeric;
begin
 select count(*),max(relevance) into matches,score from search_storefront('04465 33480',null,null,null,null,24,0) where sku='D-5468';
 if matches<>1 or score<90 then raise exception 'Independent exact OEM normalization/ranking failed: %, %',matches,score; end if;
 select count(*) into matches from search_storefront('---',null,null,null,null,24,0);
 if matches<>0 then raise exception 'Punctuation-only query matched catalogue records'; end if;
 select count(*) into matches from search_storefront(null,'Toyota','Civic',2020::smallint,null,24,0);
 if matches<>0 then raise exception 'Vehicle filters matched across unrelated fitment rows'; end if;
 select count(*) into matches from search_storefront(null,'Honda','Civic',2010::smallint,'front',24,0) where sku='D-5468';
 if matches<>1 then raise exception 'Correlated verified fitment did not match'; end if;
 if (application_readiness(18)->>'ready')<>'true' then raise exception 'Migration readiness version was not advanced'; end if;
end;
$$;
rollback;
