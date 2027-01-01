-- #25. Database thử có hai sinh viên và một Admin chưa khóa.
begin;
create function pg_temp.act_as(who text) returns void language plpgsql as $$
declare uid text := current_setting('demo.' || who);
begin
  perform set_config('request.jwt.claim.sub',uid,true);
  perform set_config('request.jwt.claims',json_build_object('sub',uid,'role','authenticated')::text,true);
end $$;

-- Chuẩn bị mốc cũ/mới dưới quyền quản lý database, sau đó thử RPC với vai trò API.
do $$
declare
  students uuid[];
  manager uuid;
  item uuid;
  category text := 't_' || gen_random_uuid()::text;
begin
  select array_agg(id order by id) into students from public.profiles
    where role = 'student' and not is_locked;
  select id into manager from public.profiles where role = 'admin' and not is_locked limit 1;
  if coalesce(cardinality(students),0) < 2 or manager is null then
    raise exception 'Cần hai sinh viên và một Admin chưa khóa.';
  end if;
  perform set_config('demo.manager',manager::text,true);
  perform set_config('demo.buyer',students[2]::text,true);
  perform pg_temp.act_as('manager');
  perform set_config('demo.before',public.admin_overview()::text,true);
  insert into public.categories(id,label) values (category,'Thử tổng quan');
  for i in 1..8 loop
    item := gen_random_uuid();
    insert into public.listings(id,owner_id,title,category_id,price,post_type,condition,description,
                                image_paths,sale_status,created_at)
    values (item,students[1],'Tin ' || i,category,case when i <= 2 then 0 else 80000 end,
      case when i = 2 then 'buy' else 'sell' end,'good','Mẫu',
      array[students[1]::text || '/' || item::text || '/cover.jpg'],
      case when i = 8 then 'removed' else 'active' end,now() - (i - 1) * interval '30 hours');
    if i = 1 then
      perform set_config('demo.item',item::text,true);
    elsif i <= 7 then
      insert into public.listing_reports(listing_id,reporter_id,reason,created_at)
        values(item,students[2],'spam',now() - i * interval '1 hour');
    end if;
  end loop;
end $$;

set local role authenticated;
do $$
declare
  before_data jsonb := current_setting('demo.before')::jsonb;
  data jsonb;
  item uuid := current_setting('demo.item')::uuid;
  buyer uuid := current_setting('demo.buyer')::uuid;
begin
  perform pg_temp.act_as('buyer');
  begin
    perform public.admin_overview();
    raise exception 'Sinh viên xem được số liệu';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_student_rows();
    raise exception 'Sinh viên xem được danh sách tài khoản';
  exception when insufficient_privilege then null; end;
  begin
    perform public.admin_listing_rows();
    raise exception 'Sinh viên xem được danh sách kiểm duyệt';
  exception when insufficient_privilege then null; end;
  perform public.submit_listing_report(item,'fraud');
  raise notice 'PASS: student cannot call admin RPCs';

  perform pg_temp.act_as('manager');
  data := public.admin_overview();
  if (data #>> '{listings,total}')::int <> (before_data #>> '{listings,total}')::int + 7
    or (data #>> '{listings,visible}')::int <> (before_data #>> '{listings,visible}')::int + 7
    or (data #>> '{listings,free}')::int <> (before_data #>> '{listings,free}')::int + 1
    or (data #>> '{listings,recent}')::int <> (before_data #>> '{listings,recent}')::int + 6
    or (data #>> '{reports,pending}')::int <> (before_data #>> '{reports,pending}')::int + 7
    or jsonb_array_length(data->'latest_listings') <> 5
    or jsonb_array_length(data->'latest_reports') <> 5
    or (data #>> '{latest_listings,0,id}')::uuid is distinct from item
    or (data #>> '{latest_reports,0,listing_id}')::uuid is distinct from item
  then raise exception 'Sai số liệu, giới hạn hoặc thứ tự mới nhất'; end if;
  raise notice 'PASS: totals, free vs buy, removed, seven days, latest five';

  perform public.admin_process_reports(item,true);
  perform public.admin_set_locked(buyer,true);
  data := public.admin_overview();
  if (data #>> '{listings,hidden}')::int <> (before_data #>> '{listings,hidden}')::int + 1
    or (data #>> '{reports,pending}')::int <> (before_data #>> '{reports,pending}')::int + 6
    or (data #>> '{reports,resolved}')::int <> (before_data #>> '{reports,resolved}')::int + 1
    or (data #>> '{students,locked}')::int <> (before_data #>> '{students,locked}')::int + 1
    or (data #>> '{students,total}')::int <> (select count(*) from public.admin_student_rows())
    or (data #>> '{students,recent}')::int <> (select count(*) from public.admin_student_rows() where is_recent)
    or (data #>> '{listings,recent}')::int <> (select count(*) from public.admin_listing_rows() where is_recent)
    or (data #>> '{listings,free}')::int <> (select count(*) from public.admin_listing_rows() where is_free)
    or not exists (select from public.admin_report_groups('resolved',(data->>'since')::timestamptz,item))
  then raise exception 'Số liệu sau cập nhật và bộ lọc không khớp'; end if;
  raise notice 'PASS: hide, lock, process, refresh, drill-down filters';
end $$;
rollback;
