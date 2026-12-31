-- Chỉ đọc. Thay hai giá trị mẫu trong phần declare trong SQL Editor bằng UID hai sinh viên thử nghiệm.
-- Cả hai phải đang mở khóa. Không ghi UID thật vào Git.
begin transaction read only;
do $$
declare
  a uuid := 'UUID_A';
  b uuid := 'UUID_B';
  who uuid;
  results jsonb := '[]';
begin
  if a = b or (select count(*) from public.profiles
      where id in (a,b) and role = 'student' and not is_locked) <> 2 then
    raise exception 'Cần hai sinh viên khác nhau, không khóa';
  end if;
  set local role authenticated;
  foreach who in array array[a,b] loop
    perform set_config('request.jwt.claim.sub',who::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',who,'role','authenticated')::text,true);
    results := results || jsonb_build_object(
      'account', case when who=a then 'A' else 'B' end,
      'own_rows',(select count(*) from public.profiles where id=who),
      'others',(select count(*) from public.profiles where id<>who),
      'editable',(select array_agg(column_name order by column_name)
        from information_schema.columns where table_schema='public' and table_name='profiles'
        and has_column_privilege('public.profiles',column_name,'UPDATE')),
      'no_insert',not has_any_column_privilege('public.profiles','INSERT'),
      'no_delete',not has_table_privilege('public.profiles','DELETE'),
      'rls',row_security_active('public.profiles') and row_security_active('storage.objects')
    );
  end loop;
  perform set_config('unipass.results',results::text,true);
end $$;
reset role;
-- Mong đợi 1, 0, avatar_url/display_name/school, true, true, true. Bucket riêng tư 2 MiB.
select r.*, b.public as bucket_public, b.file_size_limit, b.allowed_mime_types,
       (select count(*) from pg_policies where
        (schemaname='public' and tablename='profiles' and policyname='profiles_edit_own_student')
        or (schemaname='storage' and tablename='objects' and policyname='unipass_avatars_own_student')) as policies
from jsonb_to_recordset(current_setting('unipass.results')::jsonb)
  as r(account text, own_rows int, others int, editable jsonb, no_insert boolean, no_delete boolean, rls boolean)
cross join storage.buckets b where b.id='unipass-avatars';
rollback;
