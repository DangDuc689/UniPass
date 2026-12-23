-- UniPass #1. Chạy một lần bằng tài khoản quản trị migration.
-- Nếu bảng đã tồn tại, dừng để đối chiếu cấu trúc thay vì bỏ qua khác biệt.
begin;

-- Dùng chung UUID để mỗi tài khoản có tối đa một hồ sơ.
-- Xóa tài khoản Auth thì xóa hồ sơ đi kèm, không giữ hồ sơ mồ côi.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  school text,
  role text not null default 'student' check (role in ('student', 'admin')),
  is_locked boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Issue #1 chỉ cần đọc. Thu hồi cả quyền mặc định trước khi cấp lại
-- để client không thể dùng INSERT, UPSERT hoặc UPDATE tự nâng quyền.
alter table public.profiles enable row level security;
revoke all privileges on table public.profiles from public, anon, authenticated;
grant usage on schema public to authenticated;
grant select on table public.profiles to authenticated;

-- Cho phép đọc trạng thái khóa của chính mình để app giải thích lý do từ chối.
create policy profiles_read_own
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);

-- Khi quản trị viên cập nhật hồ sơ, thời điểm sửa do database quyết định.
create function public.unipass_touch_profile()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

revoke execute on function public.unipass_touch_profile() from public, anon, authenticated;
create trigger profiles_before_update
  before update on public.profiles
  for each row execute function public.unipass_touch_profile();

-- Auth tạo hồ sơ ngay trong giao dịch đăng ký. Hàm chạy với quyền của
-- chủ sở hữu để không phải cấp quyền ghi bảng cho client hay dịch vụ Auth.
-- Dùng tên bảng đầy đủ và cố định search_path để tránh gọi nhầm đối tượng.
create function public.unipass_create_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Người dùng tự khai tên. Chỉ lấy display_name, để database tự đặt
  -- role và is_locked kể cả khi client gửi thêm hai trường này.
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''), 'Sinh viên')
  );
  return new;
end;
$$;

-- Chỉ dùng qua trigger, không cho client gọi hàm đặc quyền qua API.
revoke execute on function public.unipass_create_profile() from public, anon, authenticated;
create trigger unipass_after_user_insert
  after insert on auth.users
  for each row execute function public.unipass_create_profile();

-- Cài trigger trước khi bù hồ sơ cũ để không bỏ sót đăng ký mới.
-- Nếu đã có hồ sơ thì giữ nguyên mọi dữ liệu, kể cả quyền và trạng thái khóa.
insert into public.profiles (id, display_name)
select u.id,
       coalesce(nullif(btrim(u.raw_user_meta_data ->> 'display_name'), ''), 'Sinh viên')
from auth.users as u
on conflict (id) do nothing;

commit;
