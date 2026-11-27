\set ON_ERROR_STOP on
begin;
do $$
declare evidence jsonb;
begin
 evidence:=application_readiness(17);
 if evidence->>'ready'<>'true' or (evidence->>'schemaVersion')::integer<>17 then raise exception 'Current schema was not ready'; end if;
 evidence:=application_readiness(18);
 if evidence->>'ready'<>'false' or (evidence->>'expectedSchemaVersion')::integer<>18 then raise exception 'Schema mismatch was not reported'; end if;
 if not has_function_privilege('fiaa_api','application_readiness(integer)','execute') then raise exception 'API cannot inspect readiness'; end if;
 if has_table_privilege('fiaa_api','deployment_metadata','select') then raise exception 'API has unnecessary metadata table access'; end if;
end;
$$;
rollback;
