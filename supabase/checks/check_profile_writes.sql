-- Chỉ chạy sau khi được duyệt kiểm thử ghi trên hai tài khoản thử nghiệm.
-- Thay hai UID trong SQL Editor. Chạy toàn bộ, kể cả ROLLBACK.
-- Khác với verify_profile_edit.sql, lệnh này thực sự thử UPDATE trong giao dịch.
begin;
set local lock_timeout = '3s';
do $$
declare
  a uuid := 'UUID_A';
  b uuid := 'UUID_B';
  who uuid;
  other_id uuid;
  own_count int;
  cross_count int;
  results jsonb := '[]';
begin
  if a = b or (select count(*) from public.profiles
    where id in (a,b) and role = 'student' and not is_locked) <> 2 then
    raise exception 'Cần đúng hai sinh viên thử nghiệm khác nhau, không khóa';
  end if;

  set local role authenticated;
  foreach who in array array[a,b] loop
    other_id := case when who = a then b else a end;
    perform set_config('request.jwt.claim.sub',who::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',who,'role','authenticated')::text,true);
    if auth.uid() is distinct from who then
      raise exception 'Sai danh tính kiểm thử';
    end if;

    -- Thử ghi hợp lệ để tránh kết luận nhầm khi tất cả UPDATE đều bị chặn.
    update public.profiles set display_name = 'UniPass Demo', school = 'HUTECH',
      avatar_url = null where id = who;
    get diagnostics own_count = row_count;
    update public.profiles set display_name = 'UniPass Demo', school = 'HUTECH',
      avatar_url = null where id = other_id;
    get diagnostics cross_count = row_count;
    if own_count <> 1 or cross_count <> 0 then
      raise exception 'Quyền ghi hồ sơ sai. Dừng và hoàn tác';
    end if;

    -- RLS cũng có thể trả lỗi thiếu quyền. Kiểm tra riêng GRANT để phát hiện cấp thừa.
    if has_column_privilege('public.profiles','role','UPDATE')
       or has_column_privilege('public.profiles','is_locked','UPDATE')
       or has_column_privilege('public.profiles','id','UPDATE') then
      raise exception 'Cấp thừa quyền ghi cột được bảo vệ';
    end if;
    begin
      update public.profiles set role = 'admin' where id = who;
      raise exception 'Thiếu chặn sửa role';
    exception when insufficient_privilege then null;
    end;
    begin
      update public.profiles set is_locked = true where id = who;
      raise exception 'Thiếu chặn sửa is_locked';
    exception when insufficient_privilege then null;
    end;
    begin
      update public.profiles set id = who where id = who;
      raise exception 'Thiếu chặn sửa id';
    exception when insufficient_privilege then null;
    end;

    results := results || jsonb_build_object(
      'account',case when who = a then 'A' else 'B' end,
      'own_updates',own_count,'cross_updates',cross_count,'protected_columns_denied',true);
  end loop;
  perform set_config('unipass.write_results',results::text,true);
end $$;
-- Cả hai dòng phải có 1, 0, true. Không lưu các thay đổi thử nghiệm.
select * from jsonb_to_recordset(current_setting('unipass.write_results')::jsonb)
  as r(account text, own_updates int, cross_updates int, protected_columns_denied boolean);
rollback;
