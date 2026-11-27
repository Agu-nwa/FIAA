\set ON_ERROR_STOP on
begin;
do $$
begin
  if has_table_privilege('fiaa_admin','products','insert') or has_table_privilege('fiaa_admin','products','update') or has_table_privilege('fiaa_admin','products','delete') then
    raise exception 'Admin role retains direct product write privileges';
  end if;
  if has_table_privilege('fiaa_admin','product_prices','insert') or has_table_privilege('fiaa_admin','product_fitments','update') or has_table_privilege('fiaa_admin','inventory','update') then
    raise exception 'Admin role retains direct commercial table writes';
  end if;
  if not has_table_privilege('fiaa_admin','products','select') then raise exception 'Admin role cannot read governed products'; end if;
  if not has_function_privilege('fiaa_admin','admin_save_product(uuid,text,text,text,text,text,text,text,text,numeric,numeric,numeric,text,text)','execute') then raise exception 'Admin role cannot use product draft function'; end if;
  if not has_function_privilege('fiaa_admin','admin_save_fitment(uuid,uuid,text,text,integer,integer,text,text,text,text,text,text,boolean,text)','execute') then raise exception 'Admin role cannot use fitment function'; end if;
  if has_function_privilege('fiaa_admin','withdraw_product_for_review(uuid,staff_profiles,text,text)','execute') then raise exception 'Internal withdrawal helper is exposed to admin role'; end if;
end;
$$;
rollback;
