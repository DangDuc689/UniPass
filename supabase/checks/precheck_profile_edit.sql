-- UniPass #2. Chạy trước migration trong SQL Editor dự án chung. Chỉ đọc metadata.
begin transaction read only;
select
  exists (select 1 from storage.buckets
          where id='unipass-avatars' or name='unipass-avatars') as bucket_exists,
  (select jsonb_object_agg(relname,relrowsecurity) from pg_class
   where oid in ('storage.objects'::regclass,'storage.buckets'::regclass,
                 'public.profiles'::regclass)) as rls,
  (select jsonb_agg(jsonb_build_object('table',tablename,'policy',policyname,
    'type',permissive,'roles',roles,'command',cmd,'using',qual,'check',with_check)
    order by tablename,policyname)
   from pg_policies where (schemaname='storage' and tablename in ('objects','buckets'))
      or (schemaname='public' and tablename='profiles')) as policies,
  (select jsonb_object_agg(r, jsonb_build_object(
     'update_table',has_table_privilege(r,'public.profiles','UPDATE'),
     'update_any_column',has_any_column_privilege(r,'public.profiles','UPDATE'),
     'bypass_rls',rolbypassrls or rolsuper,
     'update_columns',array(select attname from pg_attribute
       where attrelid='public.profiles'::regclass and attnum>0 and not attisdropped
       and has_column_privilege(r,'public.profiles',attnum,'UPDATE'))))
   from (select rolname as r,rolbypassrls,rolsuper from pg_roles
         where rolname in ('anon','authenticated')) as api) as profile_access;
rollback;
