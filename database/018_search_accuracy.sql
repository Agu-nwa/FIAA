-- Correlated vehicle filtering and multi-reference identifier ranking. Apply after 017_runtime_readiness.sql.
begin;

create or replace function search_storefront(
  query_text text default null, make_filter text default null, model_filter text default null,
  year_filter smallint default null, axle_filter text default null, result_limit integer default 24, result_offset integer default 0
)
returns table (
  id uuid, sku text, slug text, name text, product_kind text, category_name text,
  short_description text, axle_position text, currency char(3), amount_minor bigint,
  available_quantity integer, matched_vehicles text, relevance numeric
)
language plpgsql stable as $$
declare
  safe_query text:=nullif(trim(query_text),'');
  normalized_query text:=nullif(normalize_catalogue_key(coalesce(query_text,'')),'');
  query_terms tsquery;
begin
  if safe_query is not null and normalized_query is not null then query_terms:=websearch_to_tsquery('simple',safe_query); end if;
  return query
  select doc.id,doc.sku,doc.slug,doc.name,doc.product_kind,doc.category_name,doc.short_description,
    doc.axle_position,doc.currency,doc.amount_minor,doc.available_quantity,doc.fitment_text,
    (case
      when safe_query is null then 0
      when normalized_query is not null and normalize_catalogue_key(doc.sku)=normalized_query then 100
      when normalized_query is not null and exists(select 1 from product_oem_references r where r.product_id=doc.id and normalize_catalogue_key(r.reference)=normalized_query) then 90
      when normalized_query is not null and normalize_catalogue_key(doc.sku) like normalized_query||'%' then 75
      when normalized_query is not null and exists(select 1 from product_oem_references r where r.product_id=doc.id and normalize_catalogue_key(r.reference) like normalized_query||'%') then 70
      else 0 end
     + case when query_terms is null then 0 else ts_rank_cd(doc.search_vector,query_terms,32)*40 end
     + case when safe_query is null then 0 else greatest(similarity(lower(doc.name),lower(safe_query)),similarity(lower(doc.sku),lower(safe_query)),similarity(lower(doc.model_names),lower(safe_query)))*20 end)::numeric relevance
  from storefront_search_documents doc
  where
    (safe_query is null or (normalized_query is not null and (
      doc.search_vector@@query_terms or similarity(lower(doc.name),lower(safe_query))>0.18 or
      similarity(lower(doc.sku),lower(safe_query))>0.18 or normalize_catalogue_key(doc.sku) like '%'||normalized_query||'%' or
      exists(select 1 from product_oem_references r where r.product_id=doc.id and normalize_catalogue_key(r.reference) like '%'||normalized_query||'%')
    )))
    and (axle_filter is null or doc.axle_position=lower(trim(axle_filter)))
    and ((make_filter is null and model_filter is null and year_filter is null) or exists(
      select 1 from product_fitments pf
      join vehicle_models vm on vm.id=pf.model_id join vehicle_makes mk on mk.id=vm.make_id
      where pf.product_id=doc.id and pf.owner_verified_at is not null
        and (make_filter is null or normalize_catalogue_key(mk.name)=normalize_catalogue_key(trim(make_filter)))
        and (model_filter is null or normalize_catalogue_key(vm.name)=normalize_catalogue_key(trim(model_filter)))
        and (year_filter is null or ((pf.year_from is null or pf.year_from<=year_filter) and (pf.year_to is null or pf.year_to>=year_filter)))
    ))
  order by relevance desc,doc.name asc,doc.id
  limit least(greatest(result_limit,1),100) offset greatest(result_offset,0);
end;
$$;

update deployment_metadata set schema_version=18,updated_at=now() where singleton=true;
comment on function search_storefront is 'Searches only published products, ranks each normalized SKU/OEM identifier independently, and correlates all vehicle filters to one owner-verified fitment row.';
commit;
