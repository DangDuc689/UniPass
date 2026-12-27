-- Chạy toàn bộ trong SQL Editor. Mô phỏng vai trò PostgreSQL của Data API.
-- Không tạo tài khoản, không ghi dữ liệu, không in UUID. Cần ít nhất 2 hồ sơ.
begin transaction read only;

-- Ghi nhớ tổng số hồ sơ trước khi giới hạn quyền. Chọn một sinh viên để kiểm tra.
do $$
begin
  perform set_config('unipass.total', (select count(*)::text from public.profiles), true);
  perform set_config('request.jwt.claim.sub', (
    select id::text from public.profiles where role = 'student' order by created_at limit 1
  ), true);
end;
$$;

set local role authenticated;

-- Kỳ vọng đủ dữ liệu = true, RLS hoạt động, thấy 1 hồ sơ của mình,
-- không thấy hồ sơ khác và không được ghi cột quyền hoặc tạo hồ sơ mới.
select current_setting('unipass.total')::int >= 2 as enough_profiles,
       row_security_active('public.profiles'::regclass) as rls_active,
       count(*) filter (where id = auth.uid()) as own_rows,
       count(*) filter (where id <> auth.uid()) as other_rows,
       has_column_privilege('public.profiles', 'role', 'UPDATE') as can_change_role,
       has_column_privilege('public.profiles', 'is_locked', 'UPDATE') as can_change_lock,
       has_any_column_privilege('public.profiles', 'INSERT') as can_insert
from public.profiles;

rollback;
