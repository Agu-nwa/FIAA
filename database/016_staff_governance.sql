-- Owner-governed staff identity mapping. Apply after 015_admin_least_privilege.sql.
begin;

create or replace function admin_save_staff_profile(
  requested_staff_id uuid, requested_auth_subject text, requested_full_name text,
  requested_role text, requested_is_active boolean, change_reason text
)
returns staff_profiles
language plpgsql security definer set search_path=public,pg_temp as $$
declare actor staff_profiles:=require_staff_role(array['owner']); target staff_profiles; previous jsonb;
begin
  if nullif(trim(requested_auth_subject),'') is null or nullif(trim(requested_full_name),'') is null then raise exception 'Identity subject and full name are required' using errcode='22023'; end if;
  if requested_role not in ('owner','catalogue_manager','order_manager','content_manager','support') then raise exception 'Unsupported staff role' using errcode='22023'; end if;
  if nullif(trim(change_reason),'') is null then raise exception 'A staff change reason is required' using errcode='22023'; end if;
  if requested_staff_id is null then
    insert into staff_profiles(auth_subject,full_name,role,is_active)
    values(trim(requested_auth_subject),trim(requested_full_name),requested_role,requested_is_active) returning * into target;
    previous:=null;
  else
    select * into target from staff_profiles where id=requested_staff_id for update;
    if not found then raise exception 'Staff profile not found' using errcode='P0001'; end if;
    previous:=jsonb_build_object('fullName',target.full_name,'role',target.role,'isActive',target.is_active);
    if target.id=actor.id and (not requested_is_active or requested_role<>'owner' or trim(requested_auth_subject)<>target.auth_subject) then
      raise exception 'Owners cannot disable, demote or remap their own active identity' using errcode='P0001';
    end if;
    if target.role='owner' and target.is_active and (requested_role<>'owner' or not requested_is_active)
       and (select count(*) from staff_profiles where role='owner' and is_active)=1 then
      raise exception 'The last active owner cannot be disabled or demoted' using errcode='P0001';
    end if;
    update staff_profiles set auth_subject=trim(requested_auth_subject),full_name=trim(requested_full_name),role=requested_role,is_active=requested_is_active
    where id=requested_staff_id returning * into target;
  end if;
  insert into audit_log(staff_id,entity_type,entity_id,action,before_data,after_data)
  values(actor.id,'staff_profiles',target.id::text,case when requested_staff_id is null then 'staff_create' else 'staff_update' end,previous,
    jsonb_build_object('authSubject',target.auth_subject,'fullName',target.full_name,'role',target.role,'isActive',target.is_active,'reason',trim(change_reason)));
  return target;
end;
$$;

revoke all on function admin_save_staff_profile(uuid,text,text,text,boolean,text) from public;
grant execute on function admin_save_staff_profile(uuid,text,text,text,boolean,text) to fiaa_admin;
comment on function admin_save_staff_profile is 'Owner-only staff identity provisioning with self-lockout and last-owner protection.';
commit;
