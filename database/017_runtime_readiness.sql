-- Runtime migration compatibility evidence. Apply after 016_staff_governance.sql.
begin;
create table deployment_metadata (
  singleton boolean primary key default true check(singleton),
  schema_version integer not null check(schema_version>0),
  updated_at timestamptz not null default now()
);
insert into deployment_metadata(singleton,schema_version) values(true,17);

create or replace function application_readiness(expected_schema_version integer)
returns jsonb language sql stable security definer set search_path=public,pg_temp as $$
 select jsonb_build_object(
   'ready',schema_version=expected_schema_version,
   'schemaVersion',schema_version,
   'expectedSchemaVersion',expected_schema_version
 ) from deployment_metadata where singleton=true;
$$;
revoke all on function application_readiness(integer) from public;
grant execute on function application_readiness(integer) to fiaa_api,fiaa_admin;
comment on function application_readiness is 'Read-only runtime proof that the database schema matches the application release.';
commit;
