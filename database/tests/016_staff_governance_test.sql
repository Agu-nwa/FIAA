\set ON_ERROR_STOP on
begin;
insert into staff_profiles(auth_subject,full_name,role) values('auth-staff-owner','Staff Owner','owner');
do $$
declare owner_record staff_profiles; created staff_profiles; rejected boolean;
begin
 perform set_config('app.auth_subject','auth-staff-owner',true);
 select * into owner_record from staff_profiles where auth_subject='auth-staff-owner';
 created:=admin_save_staff_profile(null,'oidc|catalogue-1','Catalogue One','catalogue_manager',true,'New catalogue colleague approved');
 if created.role<>'catalogue_manager' or not created.is_active then raise exception 'Staff profile not created'; end if;
 created:=admin_save_staff_profile(created.id,'oidc|catalogue-1','Catalogue Manager','support',false,'Staff access withdrawn');
 if created.role<>'support' or created.is_active then raise exception 'Staff profile not updated'; end if;
 rejected:=false;
 begin perform admin_save_staff_profile(owner_record.id,owner_record.auth_subject,owner_record.full_name,'owner',false,'Attempted self disable');
 exception when raise_exception then rejected:=true;
 end;
 if not rejected then raise exception 'Owner disabled their own identity'; end if;
 if not exists(select 1 from audit_log where entity_type='staff_profiles' and entity_id=created.id::text and action='staff_update' and after_data->>'reason'='Staff access withdrawn') then raise exception 'Staff change was not audited'; end if;
end;
$$;
rollback;
