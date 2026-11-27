begin;

insert into catalogue_sources(code,title,product_kind,original_filename,file_sha256,page_count,owner_approved_at,owner_approved_by)
values('owner-test-pads','Owner Test Pads','brake_pad','pads.pdf',repeat('a',64),2,now(),'Owner');

insert into catalogue_reference_records(catalogue_id,source_key,product_kind,source_pages,oem_references,dimensions,applications,record_sha256,searchable_text)
select id,'D1210-8330','brake_pad',array[1],array['04465-02240'],'{"widthMm":139,"heightMm":56.1,"thicknessMm":17.3}',
  '[{"make":"TOYOTA","model":"Corolla","raw":"TOYOTA » Corolla"}]',repeat('b',64),'D1210-8330 04465-02240 TOYOTA Corolla'
from catalogue_sources where code='owner-test-pads';

do $$ declare found record; begin
  select * into found from search_catalogue_references('04465 02240',null,null,'brake_pad',10,0);
  if found.source_key<>'D1210-8330' then raise exception 'Exact normalized OEM lookup failed'; end if;
  select * into found from search_catalogue_references(null,'Toyota','Corolla',null,10,0);
  if found.source_key<>'D1210-8330' then raise exception 'Vehicle catalogue lookup failed'; end if;
  if (application_readiness(21)->>'ready')<>'true' then raise exception 'Schema version was not advanced'; end if;
  if not has_function_privilege('fiaa_api','search_catalogue_references(text,text,text,text,integer,integer)','execute') then raise exception 'API cannot search approved catalogue references'; end if;
  if has_table_privilege('fiaa_api','catalogue_reference_records','select') then raise exception 'API has unnecessary raw catalogue access'; end if;
end $$;

rollback;
