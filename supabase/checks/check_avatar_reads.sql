-- Chỉ đọc sau migration. Cả A và B cần có ảnh đã lưu bằng ứng dụng.
-- Thay hai UID trong SQL Editor. Chạy lại khi một tài khoản thử đã được khóa
-- với sự đồng ý của An. Truy vấn này không khóa hoặc mở khóa tài khoản.
begin transaction read only;
do $$
declare
  a uuid := 'UUID_A';
  b uuid := 'UUID_B';
  paths text[];
  locked boolean[];
  who uuid;
  visible int;
  expected int;
  results jsonb := '[]';
begin
  select array_agg(avatar_url order by (id=a) desc), array_agg(is_locked order by (id=a) desc)
    into paths, locked from public.profiles where id in (a,b) and role='student';
  if a=b or (select count(*) from storage.objects
      where bucket_id='unipass-avatars' and name=any(paths)) <> 2
      or paths[1] not like a::text || '/%' or paths[2] not like b::text || '/%' then
    raise exception 'Cần hai sinh viên khác nhau, mỗi người có ảnh riêng đã lưu';
  end if;

  for i in 1..4 loop
    who := case when i=2 then b when i=3 then null else a end;
    if i=3 then
      set local role anon;
    else
      set local role authenticated;
    end if;
    perform set_config('request.jwt.claim.sub',coalesce(who::text,''),true);
    perform set_config('request.jwt.claims',jsonb_build_object(
      'sub',who,'role',current_user,'is_anonymous',i=4)::text,true);
    if auth.uid() is distinct from who or not row_security_active('storage.objects') then
      raise exception 'Sai ngữ cảnh kiểm thử RLS';
    end if;
    expected := case when i<=2 and not locked[i] then 1 else 0 end;
    select count(*) into visible from storage.objects
      where bucket_id='unipass-avatars' and name=any(paths);
    if visible<>expected or (expected=1 and not exists (
      select 1 from storage.objects where bucket_id='unipass-avatars' and name=paths[i])) then
      raise exception 'Quyền xem ảnh không đúng ở bước %', i;
    end if;
    results := results || jsonb_build_object(
      'scenario',(array['A','B','anon','anonymous_session'])[i],
      'is_locked',locked[i],'visible_files',visible);
    reset role;
  end loop;
  perform set_config('unipass.avatar_reads',results::text,true);
end $$;
select * from jsonb_to_recordset(current_setting('unipass.avatar_reads')::jsonb)
  as r(scenario text, is_locked boolean, visible_files int);
rollback;
