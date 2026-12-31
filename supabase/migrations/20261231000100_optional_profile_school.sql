-- UniPass #2. Chỉ đổi điều kiện kiểm tra dữ liệu mới, giữ nguyên USING và quyền API.
-- Flutter lưu NULL khi chưa có trường để sinh viên vẫn đổi được tên hoặc ảnh.
begin;

alter policy profiles_edit_own_student on public.profiles
  with check (
    id = (select auth.uid()) and role = 'student' and not is_locked
    -- Cùng tập khoảng trắng Unicode và BOM mà Dart trim() loại ở hai đầu.
    and char_length(btrim(display_name,
      U&'\0009\000A\000B\000C\000D\0020\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')) between 1 and 80
    and (school is null or char_length(btrim(school,
      U&'\0009\000A\000B\000C\000D\0020\0085\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')) between 1 and 120)
    and (avatar_url is null or avatar_url ~ ('^' || id::text || '/[0-9]+[.](jpg|png)$'))
  );

commit;
