-- UniPass #2. Chạy một lần sau #1. Không cấp UPDATE toàn bảng.
begin;
do $$
begin
  -- Lúc kiểm tra, nhóm chưa có policy Storage. Nếu có thay đổi, cần xem lại
  -- vì policy PERMISSIVE khác có thể cho phép truy cập ngoài phạm vi dự kiến.
  if exists (select 1 from storage.buckets where id='unipass-avatars' or name='unipass-avatars')
     or exists (select 1 from pg_policies where schemaname='storage'
                and tablename in ('objects','buckets'))
     or not (select relrowsecurity from pg_class where oid='storage.buckets'::regclass)
     or exists (select 1 from pg_roles where rolname in ('anon','authenticated')
                and (rolbypassrls or rolsuper)) then
    raise exception 'Storage hoặc quyền API đã thay đổi. Kiểm tra lại trước khi chạy.';
  end if;
  if not (select relrowsecurity from pg_class where oid = 'public.profiles'::regclass)
     or not (select relrowsecurity from pg_class where oid = 'storage.objects'::regclass)
     or exists (select 1 from pg_policies where schemaname = 'public'
                and tablename = 'profiles' and cmd in ('ALL','UPDATE'))
     or has_any_column_privilege('authenticated','public.profiles','UPDATE')
     or has_any_column_privilege('anon','public.profiles','UPDATE') then
    raise exception 'Quyền hoặc RLS đã thay đổi. Dừng để đối chiếu với nhóm.';
  end if;
end $$;

grant update (display_name, school, avatar_url) on public.profiles to authenticated;

-- USING chọn dòng cũ, WITH CHECK kiểm tra giá trị mới. Không sửa policy đọc của #1.
create policy profiles_edit_own_student on public.profiles
  for update to authenticated
  using (id = (select auth.uid()) and role = 'student' and not is_locked
         and coalesce((select auth.jwt() ->> 'is_anonymous'), 'false') = 'false')
  with check (
    id = (select auth.uid()) and role = 'student' and not is_locked
    -- Cùng tập khoảng trắng Unicode và BOM mà Dart trim() loại ở hai đầu.
    and char_length(btrim(display_name,
      U&'\0009\000A\000B\000C\000D\0020\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')) between 1 and 80
    and school is not null and char_length(btrim(school,
      U&'\0009\000A\000B\000C\000D\0020\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')) between 1 and 120
    and (avatar_url is null or avatar_url ~ ('^' || id::text || '/[0-9]+[.](jpg|png)$'))
  );

-- Chỉ lưu đường dẫn trong bucket riêng tư, không lưu URL có token.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('unipass-avatars', 'unipass-avatars', false, 2097152,
        array['image/jpeg','image/png']);

-- FOR ALL áp dụng cho SELECT, INSERT, UPDATE và DELETE.
-- PostgreSQL dùng lại USING cho WITH CHECK khi không chỉ định riêng.
create policy unipass_avatars_own_student on storage.objects
  for all to authenticated
  using (
    bucket_id = 'unipass-avatars'
    -- Một phiên đăng nhập ẩn danh của Supabase cũng có thể mang role authenticated.
    and coalesce((select auth.jwt() ->> 'is_anonymous'), 'false') = 'false'
    and name ~ ('^' || (select auth.uid())::text || '/[0-9]+[.](jpg|png)$')
    and exists (select 1 from public.profiles
                where id = (select auth.uid()) and role = 'student' and not is_locked)
  );
commit;
