-- Dùng database thử có 3 sinh viên và 1 Admin đang hoạt động.
-- Giao dịch tự hoàn tác. Không in thông tin đăng nhập hoặc UUID.
begin;
create function pg_temp.check_ok(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then raise exception 'FAIL: %', label; end if;
  raise notice 'PASS: %', label;
end $$;

-- Chọn tài khoản thử trước khi chuyển sang quyền Data API.
do $$
declare
  students uuid[];
  manager uuid;
begin
  select array_agg(id order by id) into students from public.profiles
    where role = 'student' and not is_locked;
  select id into manager from public.profiles where role = 'admin' and not is_locked limit 1;
  if coalesce(cardinality(students),0) < 3 or manager is null then
    raise exception 'Cần ba sinh viên và một Admin chưa khóa trên database thử.';
  end if;
  perform set_config('demo.seller',students[1]::text,true);
  perform set_config('demo.buyer',students[2]::text,true);
  perform set_config('demo.outsider',students[3]::text,true);
  perform set_config('demo.manager',manager::text,true);
  perform set_config('demo.item',gen_random_uuid()::text,true);
  perform set_config('demo.category','t_' || gen_random_uuid()::text,true);
  perform set_config('demo.photo',students[1]::text || '/' || current_setting('demo.item') || '/cover.jpg',true);
end $$;

create function pg_temp.act_as(who text) returns void language plpgsql as $$
declare uid text := current_setting('demo.' || who);
begin
  perform set_config('request.jwt.claim.sub',uid,true);
  perform set_config('request.jwt.claims',json_build_object('sub',uid,'role','authenticated')::text,true);
end $$;

set local role authenticated;
do $$
declare
  item uuid := current_setting('demo.item')::uuid;
  seller uuid := current_setting('demo.seller')::uuid;
  buyer uuid := current_setting('demo.buyer')::uuid;
  category text := current_setting('demo.category');
  photo text := current_setting('demo.photo');
  chat uuid;
begin
  perform pg_temp.act_as('manager');
  insert into public.categories(id,label) values (category,'Thử nghiệm');
  perform pg_temp.check_ok(exists(select 1 from public.admin_students() where id = seller), 'Admin xem tài khoản');

  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok(exists(select 1 from public.categories where id = category), 'Danh mục mới dùng được');
  insert into public.listings(id,title,category_id,price,condition,description,image_paths)
    values (item,'Vé sự kiện',category,80000,'good','Vé mẫu',array[photo]);
  update public.listings set price = 85000 where id = item;
  perform pg_temp.check_ok(found, 'Chủ tin sửa giá');
  perform pg_temp.check_ok(not has_column_privilege('public.profiles','role','UPDATE')
    and not has_column_privilege('public.profiles','is_locked','UPDATE')
    and not has_column_privilege('public.listings','owner_id','UPDATE')
    and not has_column_privilege('public.listings','is_hidden_by_admin','UPDATE')
    and not has_table_privilege('public.listings','DELETE'), 'Không đổi vai trò, chủ tin, cờ ẩn hoặc xóa cứng');
  begin
    perform public.admin_set_hidden(item,true);
    raise exception 'Sinh viên ẩn được tin';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_set_locked(buyer,true);
    raise exception 'Sinh viên khóa được tài khoản';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_students();
    raise exception 'Sinh viên đọc được email';
  exception when insufficient_privilege then null; end;
  begin
    insert into public.categories(id,label) values ('test_new_cat','Sai quyền');
    raise exception 'Sinh viên tạo được danh mục';
  exception when insufficient_privilege then null; end;
  update public.categories set label = 'Đổi trái phép', is_hidden = true where id = category;
  perform pg_temp.check_ok(not found, 'Sinh viên không dùng được quyền quản trị');

  perform pg_temp.act_as('buyer');
  perform pg_temp.check_ok(exists(select 1 from public.listings where id = item and price = 85000),
                           'Người mua đọc được tin đang bán');
  update public.listings set price=0,sale_status='removed' where id=item;
  perform pg_temp.check_ok(not found, 'Không sửa hoặc gỡ tin của người khác');
  update public.listings set sale_status='sold' where id=item;
  perform pg_temp.check_ok(not found, 'Không đổi trạng thái tin người khác');
  insert into public.conversations(listing_id,seller_id) values (item,seller) returning id into chat;
  insert into public.messages(conversation_id,body) values (chat,'Còn hàng không?');
  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok(exists(select 1 from public.messages where conversation_id=chat), 'Chủ tin đọc tin nhắn');
  insert into public.messages(conversation_id,body) values (chat,'Còn nhé');
  perform pg_temp.act_as('outsider');
  perform pg_temp.check_ok(not exists(select 1 from public.messages where conversation_id=chat)
    and not exists(select 1 from public.conversations where id=chat), 'Người ngoài không đọc được chat dù biết mã');
  begin
    insert into public.messages(conversation_id,body) values (chat,'Ngoài cuộc');
    raise exception 'Người ngoài gửi được tin nhắn';
  exception when insufficient_privilege then null; end;
  perform pg_temp.act_as('manager');
  perform pg_temp.check_ok(not exists(select 1 from public.messages where conversation_id=chat),
                           'Admin không xem được tin nhắn riêng');
  perform public.admin_set_hidden(item,true);
  perform pg_temp.check_ok(exists(select 1 from public.admin_listings() where id=item and
    is_hidden_by_admin and sale_status='active'), 'Ẩn tin giữ nguyên trạng thái bán');
  perform pg_temp.act_as('buyer');
  perform pg_temp.check_ok(not exists(select 1 from public.listings where id=item)
    and not exists(select 1 from public.listings where id=item and sale_status='active'),
    'Không đọc được tin ẩn qua danh sách hay mã tin');

  perform pg_temp.act_as('manager');
  perform public.admin_set_hidden(item,false);
  perform public.admin_set_locked(seller,true);
  perform pg_temp.act_as('seller');
  perform pg_temp.check_ok((select is_locked from public.profiles where id=seller), 'Đọc được lý do khóa');
  begin
    insert into public.messages(conversation_id,body) values (chat,'Đã khóa');
    raise exception 'Tài khoản khóa vẫn gửi được tin nhắn';
  exception when insufficient_privilege then null; end;
  begin
    declare other uuid := gen_random_uuid();
    begin
      insert into public.listings(id,title,category_id,price,condition,description,image_paths)
        values (other,'Bài bị chặn',category,10000,'good','Mẫu',array[seller::text || '/' || other || '/test.jpg']);
    end;
    raise exception 'Tài khoản khóa vẫn đăng được tin';
  exception when insufficient_privilege or check_violation then null; end;
  perform pg_temp.act_as('manager');
  perform public.admin_set_locked(seller,false);
  perform pg_temp.act_as('seller');
  insert into public.messages(conversation_id,body) values (chat,'Đã mở khóa');
  declare other uuid := gen_random_uuid();
  begin
    insert into public.listings(id,title,category_id,price,condition,description,image_paths)
      values (other,'Bài sau mở khóa',category,10000,'good','Mẫu',array[seller::text || '/' || other || '/test.jpg']);
  end;
  perform pg_temp.check_ok(exists(select 1 from public.listings where id=item and not is_hidden_by_admin),
                           'Mở khóa xong có thể đăng tin và nhắn tin');
  perform pg_temp.act_as('manager');
  update public.categories set label='Tên mới',is_hidden=true where id=category;
  perform pg_temp.act_as('seller');
  update public.listings set sale_status='sold' where id=item;
  perform pg_temp.check_ok(exists(select 1 from public.listings where id=item and category_id=category and sale_status='sold')
    and not exists(select 1 from public.categories where id=category), 'Ẩn danh mục vẫn giữ liên kết tin cũ');
  perform pg_temp.act_as('buyer');
  perform pg_temp.check_ok((select count(*) from public.messages where conversation_id=chat) = 3,
    'Người mua vẫn đọc được lịch sử khi tin đã bán');
end $$;
rollback;
