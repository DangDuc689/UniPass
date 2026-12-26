-- Chạy sau phần ảnh đại diện #2 nếu dùng cả hai migration.
begin;
do $$
begin
  if not (select relrowsecurity from pg_class where oid = 'storage.objects'::regclass)
     or not (select relrowsecurity from pg_class where oid = 'storage.buckets'::regclass)
     or exists (select 1 from pg_policies where schemaname = 'storage'
         and tablename in ('objects','buckets') and policyname <> 'unipass_avatars_own_student')
     or exists (select 1 from pg_roles where rolname in ('anon','authenticated')
                and (rolbypassrls or rolsuper)) then
    raise exception 'Cấu hình Storage khác với #1/#2. Kiểm tra policy trước khi triển khai.';
  end if;
end $$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('unipass-listings','unipass-listings',false,5242880,
        array['image/jpeg','image/png','image/webp']);

-- Người xem chỉ lấy được ảnh thuộc tin mà chính họ được đọc theo RLS.
create policy listing_photos_read on storage.objects for select to authenticated
  using (bucket_id = 'unipass-listings' and exists (
    select 1 from public.listings l where name = any(l.image_paths)
  ));

-- Chỉ chủ tin được tải ảnh lên/thay thế trong thư mục của tin.
create policy listing_photos_owner on storage.objects for all to authenticated
  using (
    bucket_id = 'unipass-listings'
    and (select unipass_private.active_role()) = 'student'
    and name ~ ('^' || (select auth.uid())::text || '/[0-9a-f-]+/[a-zA-Z0-9_-]+[.](jpg|jpeg|png|webp)$')
    and exists (
      select 1 from public.listings l
      where l.owner_id = (select auth.uid()) and l.id::text = split_part(name,'/',2)
    )
  );

-- Hồ sơ #1 chỉ cho đọc chính mình. Cho Admin xem ảnh đại diện hiện tại
-- của sinh viên mà không mở rộng quyền đọc hoặc sửa hồ sơ qua Data API.
create function unipass_private.admin_avatar(path text) returns boolean
language sql stable security definer set search_path = '' as $$
  select unipass_private.active_role() = 'admin' and exists (
    select 1 from public.profiles p where p.role = 'student'
      and p.avatar_url = path and split_part(path, '/', 1) = p.id::text
  )
$$;
revoke all on function unipass_private.admin_avatar(text) from public, anon, authenticated;
grant execute on function unipass_private.admin_avatar(text) to authenticated;
create policy admin_read_current_avatar on storage.objects for select to authenticated
  using (bucket_id = 'unipass-avatars' and unipass_private.admin_avatar(name));
commit;
