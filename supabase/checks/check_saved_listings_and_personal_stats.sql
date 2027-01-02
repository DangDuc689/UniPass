-- Chạy với quyền quản trị trên DB thử có hai sinh viên chưa khóa và danh mục hiện.
-- Mô phỏng quyền Data API, không cần mật khẩu. Hoàn tác toàn bộ ở cuối.
begin;

create function pg_temp.act_as(uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', uid::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true);
end $$;

create function pg_temp.check_ok(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'FAIL: %', label; end if;
  raise notice 'PASS: %', label;
end $$;

do $$
declare
  students uuid[];
  seller uuid;
  buyer uuid;
  item uuid := gen_random_uuid();
  category text;
  before_seller record;
  before_buyer record;
  stats record;
  has_views boolean := to_regprocedure('public.owner_total_listing_views(uuid)') is not null;
begin
  select array_agg(id order by id) into students from public.profiles
    where role = 'student' and not is_locked;
  seller := students[1];
  buyer := students[2];
  select id into category from public.categories where not is_hidden limit 1;
  if buyer is null or category is null then
    raise exception 'Cần hai sinh viên chưa khóa và một danh mục hiện.';
  end if;

  set local role authenticated;
  perform pg_temp.act_as(buyer);
  select * into strict before_buyer from public.personal_stats();
  perform pg_temp.act_as(seller);
  select * into strict before_seller from public.personal_stats();
  perform pg_temp.check_ok(not has_table_privilege('anon','public.saved_listings','SELECT')
    and not has_function_privilege('anon','public.personal_stats()','EXECUTE')
    and not has_function_privilege('anon','public.saved_unavailable_titles(uuid[])','EXECUTE')
    and not has_any_column_privilege('public.saved_listings','UPDATE'),
    'Không cấp quyền đọc cho anon hoặc sửa bản ghi đã lưu');

  insert into public.listings(id,title,category_id,price,condition,description,image_paths)
    values (item,'Giáo trình',category,0,'good','Tặng sách',array[seller || '/' || item || '/book.jpg']);
  begin
    insert into public.saved_listings(listing_id) values (item);
    raise exception 'Lưu được tin của chính mình';
  exception when insufficient_privilege then null; end;
  perform pg_temp.act_as(buyer);
  -- Người mua đọc được tin nhưng không được ghi bằng ID người khác.
  begin
    insert into public.saved_listings(user_id,listing_id) values (seller,item);
    raise exception 'Lưu hộ người khác';
  exception when insufficient_privilege then null; end;

  insert into public.saved_listings(listing_id) values (item);
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'RPC tên tin bỏ qua tin đang bán');
  begin
    insert into public.saved_listings(listing_id) values (item);
    raise exception 'Lưu trùng';
  exception when unique_violation then null; end;
  insert into public.conversations(listing_id,seller_id) values (item,seller);
  if has_views then perform public.record_listing_view(item); end if;
  select * into strict stats from public.personal_stats();
  perform pg_temp.check_ok(stats.saved_count = before_buyer.saved_count
    and stats.conversation_count = before_buyer.conversation_count + 1,
    'Không tính lượt mình lưu, tính hội thoại bên mua');

  perform pg_temp.act_as(seller);
  perform pg_temp.check_ok(not exists (select 1 from public.saved_listings where listing_id = item),
    'Chủ tin không thấy danh tính người lưu');
  delete from public.saved_listings where listing_id = item;
  perform pg_temp.check_ok(not found, 'Không xóa được lượt lưu của người khác');
  select * into strict stats from public.personal_stats();
  perform pg_temp.check_ok(stats.active_count = before_seller.active_count + 1
    and stats.saved_count = before_seller.saved_count + 1
    and stats.conversation_count = before_seller.conversation_count + 1
    and stats.gifted_count = before_seller.gifted_count
    and case when has_views then stats.total_views = before_seller.total_views + 1
             else stats.total_views is null end, 'Thống kê chủ tin đang bán, gồm lượt lưu và hội thoại');
  update public.listings set sale_status = 'reserved' where id = item;
  select * into strict stats from public.personal_stats();
  perform pg_temp.check_ok(stats.active_count = before_seller.active_count
    and stats.reserved_count = before_seller.reserved_count + 1, 'Chuyển sang giữ chỗ');
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'Không đọc được tên theo lượt lưu của người khác');
  perform pg_temp.act_as(buyer);
  perform pg_temp.check_ok(exists (select from public.saved_unavailable_titles(array[item])
    where listing_id = item and title = 'Giáo trình')
    and not exists (select from public.listings where id = item),
    'Đã lưu tin giữ chỗ chỉ đọc được tên qua RPC');
  perform pg_temp.act_as(seller);
  update public.listings set sale_status = 'sold' where id = item;
  select * into strict stats from public.personal_stats();
  perform pg_temp.check_ok(stats.reserved_count = before_seller.reserved_count
    and stats.sold_count = before_seller.sold_count + 1
    and stats.gifted_count = before_seller.gifted_count + 1, 'Tin bán 0 đồng đã bán tính là đã tặng');

  perform pg_temp.act_as(buyer);
  perform pg_temp.check_ok(exists (select 1 from public.saved_listings s
    left join public.listings l on l.id = s.listing_id where s.listing_id = item and l.id is null),
    'Đã bán vẫn còn lượt lưu, không đọc được nội dung');
  perform pg_temp.check_ok(exists (select from public.saved_unavailable_titles(array[item])
    where listing_id = item and title = 'Giáo trình')
    and not exists (select from public.saved_unavailable_titles(array[gen_random_uuid()])),
    'Chỉ trả tên tin đã bán nằm trong danh sách yêu cầu');
  reset role;
  update public.profiles set is_locked = true where id = buyer;
  set local role authenticated;
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'Tài khoản bị khóa không đọc được tên tin đã bán dù đã lưu');
  reset role;
  update public.profiles set is_locked = false where id = buyer;
  update public.listings set is_hidden_by_admin = true where id = item;
  set local role authenticated;
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'Tin vừa đã bán vừa bị ẩn không để lộ tên');
  reset role;
  update public.listings set is_hidden_by_admin = false where id = item;
  set local role authenticated;
  delete from public.saved_listings where listing_id = item;
  perform pg_temp.check_ok(found, 'Bỏ lưu tin đã bán');
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'Sau khi bỏ lưu không còn đọc được tên tin đã bán');
  begin
    insert into public.saved_listings(listing_id) values (item);
    raise exception 'Lưu mới tin đã bán';
  exception when insufficient_privilege then null; end;

  perform pg_temp.act_as(seller);
  update public.listings set sale_status = 'active' where id = item;
  perform pg_temp.act_as(buyer);
  reset role;
  update public.profiles set is_locked = true where id = buyer;
  set local role authenticated;
  begin
    insert into public.saved_listings(listing_id) values (item);
    raise exception 'Tài khoản khóa vẫn lưu được';
  exception when insufficient_privilege then null; end;
  begin
    perform public.personal_stats();
    raise exception 'Tài khoản khóa vẫn gọi được thống kê';
  exception when insufficient_privilege then null; end;
  reset role;
  update public.profiles set is_locked = false where id = buyer;
  set local role authenticated;
  insert into public.saved_listings(listing_id) values (item);
  reset role;
  update public.listings set is_hidden_by_admin = true where id = item;
  set local role authenticated;
  perform pg_temp.check_ok(exists (select 1 from public.saved_listings s
    left join public.listings l on l.id = s.listing_id where s.listing_id = item and l.id is null),
    'Tin bị ẩn vẫn còn lượt lưu, không đọc được nội dung');
  delete from public.saved_listings where listing_id = item;
  perform pg_temp.check_ok(found, 'Bỏ lưu tin bị ẩn');
  begin
    insert into public.saved_listings(listing_id) values (item);
    raise exception 'Lưu mới tin bị ẩn';
  exception when insufficient_privilege then null; end;
  reset role;
  update public.listings set is_hidden_by_admin = false where id = item;
  set local role authenticated;
  insert into public.saved_listings(listing_id) values (item);
  perform pg_temp.act_as(seller);
  update public.listings set sale_status = 'removed' where id = item;
  select * into strict stats from public.personal_stats();
  perform pg_temp.check_ok(stats.saved_count = before_seller.saved_count
    and stats.total_views is not distinct from before_seller.total_views,
    'Bỏ qua tin đã gỡ khi đếm lượt lưu và lượt xem');
  perform pg_temp.act_as(buyer);
  perform pg_temp.check_ok(exists (select 1 from public.saved_listings s
    left join public.listings l on l.id = s.listing_id where s.listing_id = item and l.id is null),
    'Tin đã gỡ vẫn còn lượt lưu, không đọc được nội dung');
  perform pg_temp.check_ok(not exists (select from public.saved_unavailable_titles(array[item])),
    'Tin đã gỡ không để lộ tên');
  delete from public.saved_listings where listing_id = item;
  perform pg_temp.check_ok(found, 'Bỏ lưu tin đã gỡ');
end $$;

rollback;
