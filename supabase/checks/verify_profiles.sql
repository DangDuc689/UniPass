-- Chỉ đọc. Chạy sau migration bằng SQL Editor với quyền quản trị.
-- Không in tên, email hoặc mã tài khoản. Quyền quản trị có thể bỏ qua RLS.
begin transaction read only;

-- Hai tổng phải bằng nhau. Ba cột cuối phải bằng 0.
select (select count(*) from auth.users) as auth_users,
       (select count(*) from public.profiles) as profiles,
       count(*) filter (where p.id is null) as missing_profiles,
       count(*) filter (where u.id is null) as orphan_profiles,
       (select count(*) - count(distinct id) from public.profiles) as duplicates
from auth.users u full join public.profiles p on p.id = u.id;

-- Ngay sau lần tạo đầu tiên, chỉ có student / false nếu đã có tài khoản.
select role, is_locked, count(*) from public.profiles group by role, is_locked;

-- Xác nhận 8 cột, giá trị mặc định và các ràng buộc PK, FK, CHECK.
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public' and table_name = 'profiles'
order by ordinal_position;

select conname, pg_get_constraintdef(oid) as definition
from pg_constraint where conrelid = 'public.profiles'::regclass;

-- RLS phải bật, chỉ có policy SELECT cho authenticated theo auth.uid().
select relrowsecurity from pg_class where oid = 'public.profiles'::regclass;
select policyname, roles, cmd, qual, with_check from pg_policies
where schemaname = 'public' and tablename = 'profiles';

-- Chỉ authenticated được đọc. Các cột quyền ghi và gọi hàm đều phải false.
select r,
  has_table_privilege(r, 'public.profiles', 'SELECT') as can_read,
  has_any_column_privilege(r, 'public.profiles', 'INSERT') as can_insert,
  has_any_column_privilege(r, 'public.profiles', 'UPDATE') as can_update,
  has_column_privilege(r, 'public.profiles', 'role', 'UPDATE') as can_change_role,
  has_column_privilege(r, 'public.profiles', 'is_locked', 'UPDATE') as can_change_lock,
  has_table_privilege(r, 'public.profiles', 'DELETE') as can_delete,
  has_table_privilege(r, 'public.profiles', 'TRUNCATE') as can_truncate,
  has_function_privilege(r, 'public.unipass_create_profile()', 'EXECUTE') as can_call_creator
from (values ('anon'::name), ('authenticated'::name)) as api(r);

-- Cần đúng hai trigger, trạng thái O (bật bình thường).
select tgname, tgenabled, pg_get_triggerdef(oid) as definition
from pg_trigger
where (tgrelid = 'auth.users'::regclass and tgname = 'unipass_after_user_insert')
   or (tgrelid = 'public.profiles'::regclass and tgname = 'profiles_before_update');

commit;
