-- #6. Mỗi tin đính kèm tối đa một ảnh. body vẫn là bản xem trước của inbox.
begin;

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('unipass-chat-images', 'unipass-chat-images', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp']);

alter table public.messages add column image_path text,
  add constraint chat_image_path_valid check (
    image_path is null or (
      image_path ~ ('^' || conversation_id || '/' || sender_id || '/[0-9]+[.](jpg|png|webp)$')
      and body like '[Hình ảnh]%'
    )
  );
create unique index messages_image_path on public.messages(image_path)
  where image_path is not null;
grant insert (image_path) on public.messages to authenticated;

-- RLS của conversations chỉ cho hai sinh viên còn hoạt động thấy hội thoại.
create policy chat_images_upload on storage.objects for insert to authenticated
  with check (
    bucket_id = 'unipass-chat-images'
    and exists (
      select 1 from public.conversations c
      where c.id::text = split_part(name, '/', 1)
        and name ~ ('^' || c.id || '/' || (select auth.uid()) || '/[0-9]+[.](jpg|png|webp)$')
    )
  );

-- Người nhận chỉ thấy tệp sau khi đã có tin nhắn. Người gửi có thể
-- kiểm tra và dọn tệp vừa tải lên nếu việc tạo tin nhắn thất bại.
create policy chat_images_read on storage.objects for select to authenticated
  using (
    bucket_id = 'unipass-chat-images'
    and exists (
      select 1 from public.conversations c
      where c.id::text = split_part(name, '/', 1)
    )
    and (
      split_part(name, '/', 2) = (select auth.uid())::text
      or exists (select 1 from public.messages m where m.image_path = name)
    )
  );

create policy chat_images_discard on storage.objects for delete to authenticated
  using (
    bucket_id = 'unipass-chat-images'
    and split_part(name, '/', 2) = (select auth.uid())::text
    and exists (
      select 1 from public.conversations c
      where c.id::text = split_part(name, '/', 1)
    )
    and not exists (select 1 from public.messages m where m.image_path = name)
  );

-- Tránh vòng lặp RLS messages -> storage.objects -> messages khi INSERT.
-- Hàm chỉ xác nhận tệp trong thư mục của chính người gửi ở hội thoại đó.
create function unipass_private.chat_upload_exists(conversation uuid, path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select path ~ ('^' || conversation || '/' || auth.uid() || '/[0-9]+[.](jpg|png|webp)$')
    and exists (
      select 1 from storage.objects o
      where o.bucket_id = 'unipass-chat-images' and o.name = path
    )
$$;
revoke all on function unipass_private.chat_upload_exists(uuid,text) from public, anon;
grant execute on function unipass_private.chat_upload_exists(uuid,text) to authenticated;

-- Điều kiện bổ sung cho messages_send, không nới quyền nhắn tin hiện có.
create policy chat_images_attached on public.messages as restrictive
  for insert to authenticated with check (
    image_path is null or unipass_private.chat_upload_exists(conversation_id, image_path)
  );

commit;
