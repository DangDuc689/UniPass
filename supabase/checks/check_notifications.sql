-- Chỉ chạy bằng quyền quản trị trên DB thử riêng, có ba sinh viên và một Admin.
-- Có cài trigger gây lỗi có chủ đích trong giao dịch. Không chạy trên DB chung.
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

create function pg_temp.fail_notification() returns trigger language plpgsql as $$
begin
  raise exception 'Lỗi ghi thông báo giả lập';
end $$;

do $$
declare
  students uuid[];
  seller uuid;
  buyer uuid;
  other_student uuid;
  manager uuid;
  category text;
  item uuid := gen_random_uuid();
  another_item uuid := gen_random_uuid();
  notice_id uuid;
  has_saved boolean := to_regclass('public.saved_listings') is not null;
  previous_count bigint;
begin
  select array_agg(id order by id) into students from public.profiles
    where role = 'student' and not is_locked;
  seller := students[1];
  buyer := students[2];
  other_student := students[3];
  select id into manager from public.profiles where role = 'admin' and not is_locked limit 1;
  select id into category from public.categories where not is_hidden limit 1;
  if other_student is null or manager is null or category is null then
    raise exception 'Cần ba sinh viên, một Admin chưa khóa và một danh mục hiện.';
  end if;
  perform pg_temp.check_ok(exists (select from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'),
    'Đã thêm bảng vào publication');
  perform pg_temp.check_ok(not has_table_privilege('anon','public.notifications','SELECT')
    and not has_table_privilege('authenticated','public.notifications','DELETE')
    and not exists (select from information_schema.columns c
      where c.table_schema = 'public' and c.table_name = 'notifications' and c.column_name <> 'is_read'
      and has_column_privilege('authenticated','public.notifications',c.column_name,'UPDATE')),
    'Chặn đọc ẩn danh, xóa và sửa các cột ngoài is_read');

  set local role authenticated;
  perform pg_temp.act_as(seller);
  insert into public.listings(id,title,category_id,price,condition,description,image_paths)
    values (item,'Sách',category,90000,'good','Sách cũ',array[seller || '/' || item || '/book.jpg']);
  reset role;
  if has_saved then
    -- Tạo dữ liệu thử riêng cho trigger, không chạy migration #23.
    insert into public.saved_listings(user_id,listing_id) values (buyer,item);
  end if;
  set local role authenticated;
  perform pg_temp.act_as(buyer);
  begin
    insert into public.notifications(recipient_id,type,content,listing_id)
      values (buyer,'match','Tự tạo',item);
    raise exception 'Sinh viên tự tạo được thông báo';
  exception when insufficient_privilege then null; end;
  perform public.submit_listing_report(item,'spam');
  perform pg_temp.act_as(other_student);
  perform public.submit_listing_report(item,'fraud');
  perform pg_temp.act_as(manager);
  perform public.admin_process_reports(item,true);
  perform public.admin_set_hidden(item,true);
  perform pg_temp.check_ok(not exists (select from public.notifications where listing_id = item),
    'Admin không đọc được thông báo của sinh viên');
  perform pg_temp.act_as(seller);
  select id into strict notice_id from public.notifications
    where listing_id = item and type = 'hidden' and not is_read;
  perform pg_temp.check_ok((select count(*) = 1 from public.notifications where listing_id = item),
    'Chủ tin nhận đúng một thông báo khi ẩn hai lần');
  reset role;
  update public.profiles set is_locked = true where id = seller;
  set local role authenticated;
  update public.notifications set is_read = true where id = notice_id;
  perform pg_temp.check_ok(not found and not exists (select from public.notifications where id = notice_id),
    'Tài khoản bị khóa không đọc hay sửa thông báo');
  reset role;
  update public.profiles set is_locked = false where id = seller;
  set local role authenticated;
  perform pg_temp.act_as(buyer);
  update public.notifications set is_read = true where id = notice_id;
  perform pg_temp.check_ok(not found, 'Không đánh dấu được thông báo của người khác');
  perform pg_temp.check_ok((select count(*) = 1 and bool_and(recipient_id = buyer and type = 'report_processed')
    from public.notifications where listing_id = item), 'Người báo cáo thứ nhất chỉ thấy kết quả của mình');
  perform pg_temp.act_as(other_student);
  perform pg_temp.check_ok((select count(*) = 1 and bool_and(recipient_id = other_student and type = 'report_processed')
    from public.notifications where listing_id = item), 'Người báo cáo thứ hai nhận kết quả trong cùng lần xử lý');
  perform pg_temp.act_as(seller);
  update public.notifications set is_read = true where id = notice_id and not is_read;
  perform pg_temp.check_ok(found, 'Đánh dấu đã đọc của mình');
  begin
    update public.notifications set is_read = false where id = notice_id;
    raise exception 'Có thể chuyển ngược về chưa đọc';
  exception when insufficient_privilege then null; end;
  begin
    update public.notifications set recipient_id = buyer where id = notice_id;
    raise exception 'Có thể đổi người nhận';
  exception when insufficient_privilege then null; end;
  begin
    update public.notifications set content = 'Đã sửa' where id = notice_id;
    raise exception 'Có thể sửa nội dung thông báo';
  exception when insufficient_privilege then
    raise notice 'PASS: Không sửa được nội dung thông báo của mình';
  end;
  begin
    delete from public.notifications where id = notice_id;
    raise exception 'Có thể xóa thông báo';
  exception when insufficient_privilege then
    raise notice 'PASS: Không xóa được thông báo của mình';
  end;
  perform pg_temp.check_ok(exists (select from public.notifications where id = notice_id and is_read),
    'Giữ nguyên người nhận và trạng thái đã đọc');

  update public.listings set price = 80000 where id = item;
  perform pg_temp.act_as(manager);
  perform public.admin_set_hidden(item,false);
  perform pg_temp.act_as(seller);
  perform pg_temp.check_ok((select count(*) = 1 from public.notifications
    where listing_id = item and type = 'restored'), 'Chủ tin nhận thông báo hiện lại');
  update public.listings set price = 85000 where id = item;
  perform pg_temp.act_as(buyer);
  perform pg_temp.check_ok(not exists (select from public.notifications
    where listing_id = item and type = 'price_drop'), 'Không báo giảm giá tin bị ẩn hay khi tăng giá');
  perform pg_temp.act_as(seller);
  update public.listings set price = 70000 where id = item;
  update public.listings set price = 60000, sale_status = 'sold' where id = item;
  update public.listings set sale_status = 'sold' where id = item;
  reset role;
  if has_saved then
    perform pg_temp.check_ok((select count(*) = 2 and bool_and(recipient_id = buyer)
      and count(*) filter (where type = 'sold') = 1 from public.notifications
      where listing_id = item and type in ('sold','price_drop')),
      'Chỉ người lưu nhận một lần giảm giá và một lần bán, bỏ qua tin ẩn và tăng giá');
    perform pg_temp.check_ok(not exists (select from public.notifications
      where listing_id = item and type in ('sold','price_drop') and content ilike '%Sách%'),
      'Không lưu tiêu đề trong thông báo bán hoặc giảm giá');
  else
    perform pg_temp.check_ok(not exists (select from public.notifications
      where listing_id = item and type in ('sold','price_drop')), 'Chưa có #23 vẫn cập nhật được tin');
  end if;
  set local role authenticated;
  perform pg_temp.act_as(seller);
  update public.listings set sale_status = 'active' where id = item;
  if has_saved then
    update public.listings set price = 0 where id = item;
    perform pg_temp.act_as(buyer);
    perform pg_temp.check_ok((select count(*) = 2 from public.notifications
      where listing_id = item and type = 'price_drop'), 'Giảm giá về 0 vẫn nhận thêm một thông báo');
    perform pg_temp.act_as(seller);
    update public.listings set price = 60000 where id = item;
  end if;
  perform pg_temp.act_as(buyer);
  perform public.submit_listing_report(item,'spam');
  perform pg_temp.act_as(manager);
  perform public.admin_process_reports(item,false);
  perform pg_temp.act_as(buyer);
  perform pg_temp.check_ok((select count(*) = 2 from public.notifications
    where listing_id = item and type = 'report_processed'), 'Bác bỏ cũng thông báo cho người gửi');
  perform public.submit_listing_report(item,'spam');

  -- Mọi lần ghi thông báo tiếp theo đều lỗi. Các nghiệp vụ gốc vẫn phải thành công.
  reset role;
  select count(*) into previous_count from public.notifications where listing_id = item;
  create trigger simulate_notification_error before insert on public.notifications
    for each row execute function pg_temp.fail_notification();
  set local role authenticated;
  perform pg_temp.act_as(seller);
  insert into public.listings(id,title,category_id,price,condition,description,image_paths)
    values (another_item,'Sách mới',category,95000,'good','Sách',array[seller || '/' || another_item || '/book.jpg']);
  update public.listings set price = 50000 where id = item;
  perform pg_temp.act_as(manager);
  perform public.admin_process_reports(item,true);
  reset role;
  perform pg_temp.check_ok(exists (select from public.listings where id = another_item)
    and exists (select from public.listings where id = item and price = 50000 and is_hidden_by_admin)
    and (select count(*) = 3 from public.listing_reports where listing_id = item and status = 'resolved')
    and (select count(*) = previous_count from public.notifications where listing_id = item),
    'Lỗi ghi thông báo không hủy đăng tin, cập nhật giá, xử lý báo cáo và ẩn tin');
end $$;

rollback;
