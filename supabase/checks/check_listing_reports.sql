-- Chạy sau migration #22 trên database thử. Không giữ lại dữ liệu mẫu.
begin;
do $$
declare
  users uuid[];
  manager uuid;
begin
  select array_agg(id order by id) into users from public.profiles
    where role = 'student' and not is_locked;
  select id into manager from public.profiles where role = 'admin' and not is_locked limit 1;
  if coalesce(cardinality(users), 0) < 3 or manager is null then
    raise exception 'Cần ba sinh viên và một Admin chưa khóa.';
  end if;
  perform set_config('demo.seller',users[1]::text,true);
  perform set_config('demo.first',users[2]::text,true);
  perform set_config('demo.second',users[3]::text,true);
  perform set_config('demo.manager',manager::text,true);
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
  item uuid := gen_random_uuid();
  category text := 't_' || gen_random_uuid()::text;
  buyer uuid := current_setting('demo.first')::uuid;
  manager uuid := current_setting('demo.manager')::uuid;
begin
  perform pg_temp.act_as('manager');
  insert into public.categories(id,label) values (category,'Thử báo cáo');
  perform pg_temp.act_as('seller');
  insert into public.listings(id,title,category_id,price,condition,description,image_paths)
    values (item,'Vé sự kiện',category,80000,'good','Vé mẫu',
      array[auth.uid()::text || '/' || item::text || '/cover.jpg']);
  begin
    perform public.submit_listing_report(item,'spam');
    raise exception 'Chủ tin báo cáo được';
  exception when insufficient_privilege then null; end;

  perform pg_temp.act_as('first');
  begin
    insert into public.listing_reports(listing_id,reporter_id,reason)
      values (item,current_setting('demo.second')::uuid,'spam');
    raise exception 'Giả mạo được người báo cáo';
  exception when insufficient_privilege then null; end;
  begin
    perform public.submit_listing_report(item,'invalid');
    raise exception 'Chấp nhận lý do không hợp lệ';
  exception when check_violation then null; end;
  perform public.submit_listing_report(item,'fraud','  Ghi chú  ');
  begin
    perform public.submit_listing_report(item,'spam');
    raise exception 'Gửi trùng khi đang chờ';
  exception when unique_violation then null; end;
  begin
    update public.listing_reports set status = 'dismissed' where listing_id = item;
    raise exception 'Sửa được trạng thái';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_process_reports(item,false);
    raise exception 'Sinh viên gọi được RPC xử lý';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_report_groups('pending');
    raise exception 'Sinh viên đọc được hàng chờ';
  exception when insufficient_privilege then null; end;
  if not exists (select from public.listing_reports where listing_id = item
                 and reporter_id = buyer and note = 'Ghi chú') then
    raise exception 'Không đọc được báo cáo của mình';
  end if;
  perform pg_temp.act_as('second');
  if exists (select from public.listing_reports where listing_id = item) then
    raise exception 'Đọc được báo cáo của người khác';
  end if;
  perform public.submit_listing_report(item,'spam');
  raise notice 'PASS: quyền sinh viên, danh tính, lý do, chống trùng, riêng tư';

  perform pg_temp.act_as('manager');
  if (select count(*) from public.admin_report_groups('pending') where id = item) <> 1
     or (select jsonb_array_length(reports) from public.admin_report_groups('pending') where id = item) <> 2
  then raise exception 'Không gom đúng hai lượt theo tin'; end if;
  perform public.admin_process_reports(item,false);
  begin
    perform public.admin_process_reports(item,true);
    raise exception 'Ẩn được tin khi nhóm đã đóng';
  exception when no_data_found then null; end;
  if (select count(*) from public.listing_reports where listing_id = item
      and status = 'dismissed' and processed_by = manager and processed_at is not null) <> 2
  then raise exception 'Bỏ qua chưa đóng toàn bộ nhóm'; end if;
  perform public.admin_set_locked(buyer,true);
  perform pg_temp.act_as('first');
  begin
    perform public.submit_listing_report(item,'other');
    raise exception 'Tài khoản bị khóa gửi được';
  exception when insufficient_privilege then null; end;
  perform pg_temp.act_as('manager');
  perform public.admin_set_locked(buyer,false);
  perform pg_temp.act_as('first');
  if not exists (select from public.listings where id = item) then
    raise exception 'Bỏ qua làm mất tin';
  end if;
  raise notice 'PASS: gom theo tin, bỏ qua, xử lý lặp và khóa tài khoản';

  perform public.submit_listing_report(item,'wrong_category');
  perform pg_temp.act_as('second');
  perform public.submit_listing_report(item,'prohibited');
  perform pg_temp.act_as('manager');
  perform public.admin_process_reports(item,true);
  if not exists (select from public.listings where id = item and is_hidden_by_admin and sale_status = 'active')
    or (select count(*) from public.listing_reports where listing_id = item and status = 'resolved'
        and processed_by = manager and processed_at is not null) <> 2
    or exists (select from public.listing_reports where listing_id = item and status = 'pending')
  then raise exception 'Ẩn tin hoặc xử lý báo cáo sai'; end if;
  perform pg_temp.act_as('first');
  if exists (select from public.listings where id = item) then raise exception 'Tin ẩn vẫn công khai'; end if;
  begin
    perform public.submit_listing_report(item,'other');
    raise exception 'Báo cáo được tin ẩn';
  exception when insufficient_privilege then null; end;
  raise notice 'PASS: báo cáo lại, ẩn tin, giữ trạng thái bán, đóng cả nhóm và ẩn khỏi Khám phá';
end $$;
rollback;
