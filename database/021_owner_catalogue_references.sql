-- Searchable owner-supplied catalogue evidence. This layer does not imply price,
-- stock, warranty, axle position or storefront publication approval.

begin;

create table catalogue_sources (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check(code ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  title text not null,
  product_kind text not null check(product_kind in ('brake_pad','brake_shoe')),
  original_filename text not null,
  file_sha256 text not null check(file_sha256 ~ '^[a-f0-9]{64}$'),
  page_count integer not null check(page_count > 0),
  owner_approved_at timestamptz,
  owner_approved_by text,
  imported_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint catalogue_approval_complete check((owner_approved_at is null) = (owner_approved_by is null))
);

create table catalogue_reference_records (
  id uuid primary key default gen_random_uuid(),
  catalogue_id uuid not null references catalogue_sources(id) on delete restrict,
  source_key text not null,
  product_kind text not null check(product_kind in ('brake_pad','brake_shoe')),
  source_pages integer[] not null check(cardinality(source_pages) > 0),
  oem_references text[] not null default '{}',
  manufacturer_numbers text[] not null default '{}',
  fmsi_references text[] not null default '{}',
  dimensions jsonb,
  applications jsonb not null default '[]'::jsonb check(jsonb_typeof(applications) = 'array'),
  extraction_warnings text[] not null default '{}',
  page_evidence jsonb not null default '[]'::jsonb check(jsonb_typeof(page_evidence) = 'array'),
  record_sha256 text not null check(record_sha256 ~ '^[a-f0-9]{64}$'),
  searchable_text text not null,
  imported_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(catalogue_id, source_key)
);

create index catalogue_reference_key_idx on catalogue_reference_records(normalize_catalogue_key(source_key));
create index catalogue_reference_search_idx on catalogue_reference_records using gin(to_tsvector('simple', searchable_text));
create index catalogue_reference_trigram_idx on catalogue_reference_records using gin(searchable_text gin_trgm_ops);

create view public_catalogue_reference_records as
select r.id,r.source_key,r.product_kind,r.source_pages,r.oem_references,r.manufacturer_numbers,
  r.fmsi_references,r.dimensions,r.applications,r.extraction_warnings,s.code as catalogue_code,s.title as catalogue_title
from catalogue_reference_records r
join catalogue_sources s on s.id=r.catalogue_id
where s.owner_approved_at is not null;

create function search_catalogue_references(
  query_text text default null,
  make_filter text default null,
  model_filter text default null,
  kind_filter text default null,
  result_limit integer default 24,
  result_offset integer default 0
) returns table (
  id uuid,source_key text,product_kind text,source_pages integer[],oem_references text[],
  manufacturer_numbers text[],fmsi_references text[],dimensions jsonb,applications jsonb,
  extraction_warnings text[],catalogue_code text,catalogue_title text,relevance numeric
) language sql stable security definer set search_path=public,pg_temp as $$
  with candidates as (
    select r.*,
      case
        when nullif(trim(query_text),'') is null then 0
        when normalize_catalogue_key(r.source_key)=normalize_catalogue_key(trim(query_text)) then 100
        when exists(select 1 from unnest(r.oem_references||r.manufacturer_numbers||r.fmsi_references) ref where normalize_catalogue_key(ref)=normalize_catalogue_key(trim(query_text))) then 90
        else ts_rank_cd(to_tsvector('simple',r.searchable_text),websearch_to_tsquery('simple',trim(query_text)),32)*40+
          similarity(lower(r.searchable_text),lower(trim(query_text)))*20
      end::numeric relevance
    from catalogue_reference_records r join catalogue_sources s on s.id=r.catalogue_id
    where s.owner_approved_at is not null
      and (kind_filter is null or r.product_kind=kind_filter)
      and (make_filter is null or lower(r.applications::text) like '%'||lower(trim(make_filter))||'%')
      and (model_filter is null or lower(r.applications::text) like '%'||lower(trim(model_filter))||'%')
      and (nullif(trim(query_text),'') is null or to_tsvector('simple',r.searchable_text) @@ websearch_to_tsquery('simple',trim(query_text))
        or normalize_catalogue_key(r.source_key)=normalize_catalogue_key(trim(query_text))
        or exists(select 1 from unnest(r.oem_references||r.manufacturer_numbers||r.fmsi_references) ref where normalize_catalogue_key(ref)=normalize_catalogue_key(trim(query_text)))
        or similarity(lower(r.searchable_text),lower(trim(query_text)))>0.12)
  )
  select c.id,c.source_key,c.product_kind,c.source_pages,c.oem_references,c.manufacturer_numbers,
    c.fmsi_references,c.dimensions,c.applications,c.extraction_warnings,s.code,s.title,c.relevance
  from candidates c join catalogue_sources s on s.id=c.catalogue_id
  order by c.relevance desc,c.source_key
  limit least(greatest(result_limit,1),100) offset greatest(result_offset,0);
$$;

revoke all on catalogue_sources,catalogue_reference_records,public_catalogue_reference_records from public;
grant select on public_catalogue_reference_records to fiaa_api,fiaa_admin;
grant execute on function search_catalogue_references(text,text,text,text,integer,integer) to fiaa_api,fiaa_admin;

update deployment_metadata set schema_version=21,updated_at=now() where singleton=true;

comment on view public_catalogue_reference_records is 'Owner-approved catalogue reference evidence only; it never represents live price, stock, warranty or product publication.';

commit;
