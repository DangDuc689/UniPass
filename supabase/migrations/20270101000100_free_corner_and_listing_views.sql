-- UniPass #20: Góc đồ miễn phí và lượt xem tin.
-- Chạy sau 20261224000100_marketplace_access.sql (#8).
-- Không thêm cột mới vào public.listings và không sửa RLS gốc của listings/profiles.
-- Tin cho tặng miễn phí là tin đăng bán (post_type = 'sell') có price = 0.
begin;

-- Bảng ghi nhận mỗi lượt xem duy nhất theo cơ chế 1 tài khoản = 1 lượt xem cho mỗi tin.
create table if not exists public.listing_views (
  listing_id uuid not null references public.listings(id) on delete cascade,
  viewer_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (listing_id, viewer_id)
);

-- Nếu database đã từng chạy bản cũ (có cột viewed_on), tự động gộp bản ghi trùng
-- và chuyển khóa chính sang (listing_id, viewer_id) để chạy lại file này vẫn an toàn.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'listing_views'
      and column_name = 'viewed_on'
  ) then
    delete from public.listing_views a
    using public.listing_views b
    where a.listing_id = b.listing_id
      and a.viewer_id = b.viewer_id
      and (
        a.created_at > b.created_at
        or (a.created_at = b.created_at and a.ctid > b.ctid)
      );

    alter table public.listing_views drop constraint if exists listing_views_pkey;
    alter table public.listing_views drop column viewed_on;
    alter table public.listing_views add primary key (listing_id, viewer_id);
  end if;
end $$;

-- Khóa toàn bộ truy cập bảng trực tiếp từ client: sinh viên không thể đọc viewer_id
-- hoặc tự chèn/sửa/xóa lượt xem. Mọi thao tác đều đi qua các RPC bên dưới.
alter table public.listing_views enable row level security;
revoke all on public.listing_views from public, anon, authenticated;

-- Ghi nhận lượt xem khi mở Chi tiết tin và trả về tổng lượt xem hiện tại của tin.
-- Quy tắc:
--   - Chỉ ghi nhận khi người xem là sinh viên đang hoạt động (không bị khóa), không phải chủ tin,
--     và tin đang công khai (sale_status = 'active', is_hidden_by_admin = false).
--   - Mỗi tài khoản chỉ tính tối đa 1 lượt xem duy nhất cho mỗi tin.
--   - Chủ tin hoặc Admin mở tin không làm tăng lượt xem nhưng vẫn đọc được tổng lượt xem.
create or replace function public.record_listing_view(target_listing_id uuid)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role text := unipass_private.active_role();
  v_uid uuid := auth.uid();
  v_owner_id uuid;
  v_sale_status text;
  v_is_hidden boolean;
  v_view_count bigint := 0;
begin
  if v_role is null or v_role not in ('student', 'admin') or v_uid is null then
    raise insufficient_privilege;
  end if;

  select l.owner_id, l.sale_status, l.is_hidden_by_admin
    into v_owner_id, v_sale_status, v_is_hidden
  from public.listings l
  where l.id = target_listing_id;

  if not found then
    return 0;
  end if;

  if v_role = 'student'
     and v_owner_id <> v_uid
     and not v_is_hidden
     and v_sale_status = 'active' then
    insert into public.listing_views (listing_id, viewer_id)
    values (target_listing_id, v_uid)
    on conflict (listing_id, viewer_id) do nothing;
  end if;

  if v_role = 'admin'
     or (v_owner_id = v_uid and v_sale_status <> 'removed')
     or (not v_is_hidden and v_sale_status = 'active') then
    select count(*)::bigint
      into v_view_count
    from public.listing_views lv
    where lv.listing_id = target_listing_id;
  end if;

  return coalesce(v_view_count, 0);
end $$;

-- Đọc tổng lượt xem cho danh sách mã tin mà người gọi được phép xem (dùng cho Tin của tôi & Chi tiết).
create or replace function public.listing_view_counts(target_listing_ids uuid[])
returns table(listing_id uuid, view_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_role text := unipass_private.active_role();
  v_uid uuid := auth.uid();
begin
  if v_role is null or v_role not in ('student', 'admin') or v_uid is null then
    raise insufficient_privilege;
  end if;

  return query
  select l.id, count(lv.viewer_id)::bigint
  from public.listings l
  left join public.listing_views lv on lv.listing_id = l.id
  where l.id = any(coalesce(target_listing_ids, '{}'::uuid[]))
    and (
      v_role = 'admin'
      or (l.owner_id = v_uid and l.sale_status <> 'removed')
      or (not l.is_hidden_by_admin and l.sale_status = 'active')
    )
  group by l.id;
end $$;

-- Bàn giao cho #23 (Thống kê cá nhân trong Hồ sơ):
-- Trả về tổng lượt xem trên tất cả các tin chưa bị gỡ (sale_status <> 'removed') của chủ tin,
-- khớp với tổng lượt xem đang hiển thị trong tab Tin của tôi.
create or replace function public.owner_total_listing_views(target_owner_id uuid default null)
returns bigint
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_role text := unipass_private.active_role();
  v_uid uuid := auth.uid();
  v_owner_id uuid;
  v_total bigint := 0;
begin
  if v_role is null or v_role not in ('student', 'admin') or v_uid is null then
    raise insufficient_privilege;
  end if;

  v_owner_id := coalesce(target_owner_id, v_uid);
  if v_role <> 'admin' and v_owner_id <> v_uid then
    raise insufficient_privilege;
  end if;

  select count(*)::bigint
    into v_total
  from public.listing_views lv
  join public.listings l on l.id = lv.listing_id
  where l.owner_id = v_owner_id
    and l.sale_status <> 'removed';

  return coalesce(v_total, 0);
end $$;

revoke all on function public.record_listing_view(uuid),
  public.listing_view_counts(uuid[]),
  public.owner_total_listing_views(uuid)
  from public, anon, authenticated;

grant execute on function public.record_listing_view(uuid),
  public.listing_view_counts(uuid[]),
  public.owner_total_listing_views(uuid)
  to authenticated;

commit;
