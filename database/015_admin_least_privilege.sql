-- Force administration writes through audited security-definer functions.
begin;

revoke insert, update, delete, truncate, references, trigger on all tables in schema public from fiaa_admin;
grant select on all tables in schema public to fiaa_admin;
revoke usage, update on all sequences in schema public from fiaa_admin;
grant select on all sequences in schema public to fiaa_admin;

alter default privileges in schema public revoke insert, update, delete, truncate, references, trigger on tables from fiaa_admin;

comment on role fiaa_admin is
'Staff API role: read access plus explicitly granted governed functions; direct table mutation is prohibited.';

commit;
