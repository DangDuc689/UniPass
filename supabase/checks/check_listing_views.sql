-- UniPass #20: Kiểm tra quyền và quy tắc ghi nhận lượt xem tin (cơ chế 1 người = 1 view).
-- Dùng database thử có ít nhất 3 sinh viên và 1 Admin đang hoạt động.
-- Giao dịch tự hoàn tác (rollback) để không để lại dữ liệu rác.
begin;

create function pg_temp.check_ok(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then raise exception 'FAIL: %', label; end if;
  raise notice 'PASS: %', label;
end $$;

do $$
declare
  students uuid[];
  manager uuid;
begin
  select array_agg(id order by id) into students from public.profiles
    where role = 'student' and not is_locked;
  select id into manager from public.profiles where role = 'admin' and not is_locked limit 1;
  if coalesce(cardinality(students), 0) < 3 or manager is null then
    raise exception 'Cần ít nhất ba sinh viên và một Admin chưa khóa trên database thử.';
  end if;
  perform set_config('demo.seller', students[1]::text, true);
  perform set_config('demo.buyer', students[2]::text, true);
  perform set_config('demo.outsider', students[3]::text, true);
  perform set_config('demo.manager', manager::text, true);
  perform set_config('demo.item', gen_random_uuid()::text, true);
  perform set_config('demo.item_removed', gen_random_uuid()::text, true);
  perform set_config('demo.photo_1', students[1]::text || '/' || current_setting('demo.item') || '/cover.jpg', true);
  perform set_config('demo.photo_2', students[1]::text || '/' || current_setting('demo.item_removed') || '/cover.jpg', true);
end $$;

create function pg_temp.act_as(who text) returns void language plpgsql as $$
declare uid text := current_setting('demo.' || who);
begin
  perform set_config('request.jwt.claim.sub', uid, true);
  perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
end $$;

set local role authenticated;
do $$
declare
  item uuid := current_setting('demo.item')::uuid;
  item_removed uuid := current_setting('demo.item_removed')::uuid;
  seller uuid := current_setting('demo.seller')::uuid;
  photo_1 text := current_setting('demo.photo_1');
  photo_2 text := current_setting('demo.photo_2');
  v_count bigint;
begin
  -- 1. Sinh viên không được đọc/ghi trực tiếp bảng listing_views.
  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok(
    not has_table_privilege('public.listing_views', 'SELECT')
    and not has_table_privilege('public.listing_views', 'INSERT')
    and not has_table_privilege('public.listing_views', 'UPDATE')
    and not has_table_privilege('public.listing_views', 'DELETE'),
    'Sinh viên không có quyền truy cập trực tiếp bảng listing_views'
  );

  -- 2. Chủ tin đăng 1 tin miễn phí (price = 0) và 1 tin sẽ gỡ sau.
  insert into public.listings(id, title, category_id, post_type, price, condition, description, image_paths)
    values (item, 'Giáo trình miễn phí', 'textbooks', 'sell', 0, 'good', 'Tặng sinh viên năm nhất', array[photo_1]);
  insert into public.listings(id, title, category_id, post_type, price, condition, description, image_paths)
    values (item_removed, 'Tin sẽ gỡ', 'textbooks', 'sell', 50000, 'good', 'Tin kiểm thử gỡ', array[photo_2]);

  -- 3. Chủ tin tự mở chi tiết không tăng lượt xem.
  v_count := public.record_listing_view(item);
  perform pg_temp.check_ok(v_count = 0, 'Chủ tin tự xem không tăng lượt xem');

  -- 4. Cùng một tài khoản khác mở nhiều lần chỉ tính 1 lượt duy nhất.
  perform pg_temp.act_as('buyer');
  perform pg_temp.check_ok(public.record_listing_view(item) = 1, 'Lần xem đầu của tài khoản 1 tăng lên 1');
  perform pg_temp.check_ok(public.record_listing_view(item) = 1, 'Lần xem thứ 2 của cùng tài khoản không tăng');
  perform pg_temp.check_ok(public.record_listing_view(item) = 1, 'Lần xem thứ 3 của cùng tài khoản không tăng');

  -- Xem thêm tin thứ hai trước khi gỡ.
  perform pg_temp.check_ok(public.record_listing_view(item_removed) = 1, 'Tin thứ hai ghi nhận 1 lượt xem');

  -- 5. Sinh viên khác không đọc được tổng lượt xem của chủ tin.
  begin
    perform public.owner_total_listing_views(seller);
    raise exception 'Sinh viên khác đọc được tổng lượt xem của chủ tin';
  exception when insufficient_privilege then null; end;

  -- 6. Chủ tin đọc tổng lượt xem (cả 2 tin chưa gỡ = 2).
  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok(public.owner_total_listing_views() = 2, 'Chủ tin đọc đúng tổng lượt xem (2)');

  -- Gỡ tin thứ hai: tổng lượt xem chỉ tính tin chưa gỡ (= 1), người khác mở tin đã gỡ không tăng.
  update public.listings set sale_status = 'removed' where id = item_removed;
  perform pg_temp.check_ok(public.owner_total_listing_views() = 1, 'Gỡ tin xong tổng lượt xem khớp Tin của tôi (1)');
  perform pg_temp.act_as('outsider');
  perform pg_temp.check_ok(public.record_listing_view(item_removed) = 0, 'Tin đã gỡ không ghi nhận thêm lượt xem');

  -- 7. Tin bị Admin ẩn không ghi nhận thêm lượt xem.
  perform pg_temp.act_as('manager');
  perform public.admin_set_hidden(item, true);
  perform pg_temp.act_as('outsider');
  perform pg_temp.check_ok(public.record_listing_view(item) = 0, 'Tin bị Admin ẩn không ghi nhận thêm lượt xem');
  perform pg_temp.act_as('manager');
  perform pg_temp.check_ok(public.record_listing_view(item) = 1, 'Admin mở tin không làm tăng lượt xem');
  perform public.admin_set_hidden(item, false);

  -- 8. Tài khoản thứ 2 (outsider) mở tin đang hiện -> tăng lên 2; mở lại vẫn là 2.
  perform pg_temp.act_as('outsider');
  perform pg_temp.check_ok(public.record_listing_view(item) = 2, 'Tài khoản khác thứ 2 xem tăng lên 2');
  perform pg_temp.check_ok(public.record_listing_view(item) = 2, 'Tài khoản khác thứ 2 xem lại vẫn là 2');

  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok(
    (select view_count from public.listing_view_counts(array[item]) where listing_id = item) = 2,
    'listing_view_counts trả đúng 2 lượt xem'
  );
  perform pg_temp.check_ok(public.owner_total_listing_views() = 2, 'Tổng lượt xem của chủ tin cập nhật thành 2');
end $$;

rollback;
