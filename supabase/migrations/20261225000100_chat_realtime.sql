-- UniPass #6. Chạy sau #1, #2 (nếu dùng) và #8.
-- Bật Supabase Realtime cho hội thoại/tin nhắn và bổ sung RPC chỉ đọc siêu dữ liệu
-- cần thiết mà không sửa RLS gốc của profiles, listings, conversations, messages.
begin;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'conversations'
  ) then
    alter publication supabase_realtime add table public.conversations;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

create index if not exists messages_history_desc
  on public.messages(conversation_id, created_at desc, id desc);

-- Trả về danh sách hội thoại của sinh viên đang đăng nhập kèm thông tin món đồ,
-- đối phương và tin nhắn mới nhất. Không lộ hội thoại của người khác hoặc cho Admin.
create function public.chat_conversations()
returns table(
  id uuid,
  listing_id uuid,
  buyer_id uuid,
  seller_id uuid,
  created_at timestamptz,
  listing_title text,
  listing_price bigint,
  listing_post_type text,
  listing_sale_status text,
  listing_is_hidden boolean,
  listing_cover_path text,
  partner_id uuid,
  partner_name text,
  partner_school text,
  partner_avatar_path text,
  last_message_body text,
  last_message_sender_id uuid,
  last_message_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if unipass_private.active_role() is distinct from 'student' or v_uid is null then
    raise insufficient_privilege;
  end if;

  return query
  select
    c.id,
    c.listing_id,
    c.buyer_id,
    c.seller_id,
    c.created_at,
    l.title,
    l.price,
    l.post_type,
    l.sale_status,
    l.is_hidden_by_admin,
    case
      when not l.is_hidden_by_admin or l.owner_id = v_uid then l.image_paths[1]
      else null
    end,
    p.id,
    p.display_name,
    p.school,
    p.avatar_url,
    lm.body,
    lm.sender_id,
    lm.created_at
  from public.conversations c
  join public.listings l on l.id = c.listing_id
  join public.profiles p on p.id = case
    when c.buyer_id = v_uid then c.seller_id
    else c.buyer_id
  end
  left join lateral (
    select m.body, m.sender_id, m.created_at
    from public.messages m
    where m.conversation_id = c.id
    order by m.created_at desc, m.id desc
    limit 1
  ) lm on true
  where v_uid in (c.buyer_id, c.seller_id)
  order by coalesce(lm.created_at, c.created_at) desc, c.id;
end $$;

-- Trả về siêu dữ liệu một hội thoại cụ thể nếu người gọi là một trong hai bên.
create function public.chat_conversation_by_id(target_conversation_id uuid)
returns table(
  id uuid,
  listing_id uuid,
  buyer_id uuid,
  seller_id uuid,
  created_at timestamptz,
  listing_title text,
  listing_price bigint,
  listing_post_type text,
  listing_sale_status text,
  listing_is_hidden boolean,
  listing_cover_path text,
  partner_id uuid,
  partner_name text,
  partner_school text,
  partner_avatar_path text,
  last_message_body text,
  last_message_sender_id uuid,
  last_message_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if unipass_private.active_role() is distinct from 'student' or v_uid is null then
    raise insufficient_privilege;
  end if;

  return query
  select
    c.id,
    c.listing_id,
    c.buyer_id,
    c.seller_id,
    c.created_at,
    l.title,
    l.price,
    l.post_type,
    l.sale_status,
    l.is_hidden_by_admin,
    case
      when not l.is_hidden_by_admin or l.owner_id = v_uid then l.image_paths[1]
      else null
    end,
    p.id,
    p.display_name,
    p.school,
    p.avatar_url,
    lm.body,
    lm.sender_id,
    lm.created_at
  from public.conversations c
  join public.listings l on l.id = c.listing_id
  join public.profiles p on p.id = case
    when c.buyer_id = v_uid then c.seller_id
    else c.buyer_id
  end
  left join lateral (
    select m.body, m.sender_id, m.created_at
    from public.messages m
    where m.conversation_id = c.id
    order by m.created_at desc, m.id desc
    limit 1
  ) lm on true
  where c.id = target_conversation_id
    and v_uid in (c.buyer_id, c.seller_id);
end $$;

-- Trả về tên hiển thị và trường học của người bán cho các tin mà người gọi được phép đọc.
create function public.public_listing_sellers(target_listing_ids uuid[])
returns table(
  listing_id uuid,
  seller_name text,
  seller_school text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_role text := unipass_private.active_role();
  v_uid uuid := auth.uid();
begin
  if v_role is null or v_role not in ('student', 'admin') or v_uid is null then
    raise insufficient_privilege;
  end if;

  return query
  select l.id, p.display_name, p.school
  from public.listings l
  join public.profiles p on p.id = l.owner_id
  where l.id = any(coalesce(target_listing_ids, '{}'::uuid[]))
    and (
      v_role = 'admin'
      or l.owner_id = v_uid
      or (not l.is_hidden_by_admin and l.sale_status = 'active')
    );
end $$;

revoke all on function public.chat_conversations(),
  public.chat_conversation_by_id(uuid),
  public.public_listing_sellers(uuid[])
  from public, anon, authenticated;
grant execute on function public.chat_conversations(),
  public.chat_conversation_by_id(uuid),
  public.public_listing_sellers(uuid[])
  to authenticated;

-- Cho phép hai bên trong hội thoại xem lại ảnh bìa tin (kể cả khi đã bán/giữ chỗ),
-- nhưng vẫn chặn ảnh của tin bị Admin ẩn kiểm duyệt.
create function unipass_private.chat_listing_cover(path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select unipass_private.active_role() = 'student'
    and auth.uid() is not null
    and exists (
      select 1
      from public.conversations c
      join public.listings l on l.id = c.listing_id
      where auth.uid() in (c.buyer_id, c.seller_id)
        and not l.is_hidden_by_admin
        and l.image_paths[1] = path
    )
$$;

-- Cho phép hai bên trong hội thoại tải ảnh đại diện hiện tại của đối phương.
create function unipass_private.chat_partner_avatar(path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select unipass_private.active_role() = 'student'
    and auth.uid() is not null
    and exists (
      select 1
      from public.conversations c
      join public.profiles p on p.id = case
        when c.buyer_id = auth.uid() then c.seller_id
        else c.buyer_id
      end
      where auth.uid() in (c.buyer_id, c.seller_id)
        and p.avatar_url = path
        and split_part(path, '/', 1) = p.id::text
    )
$$;

revoke all on function unipass_private.chat_listing_cover(text),
  unipass_private.chat_partner_avatar(text)
  from public, anon, authenticated;
grant execute on function unipass_private.chat_listing_cover(text),
  unipass_private.chat_partner_avatar(text)
  to authenticated;

create policy chat_read_listing_cover on storage.objects for select to authenticated
  using (bucket_id = 'unipass-listings' and unipass_private.chat_listing_cover(name));

create policy chat_read_partner_avatar on storage.objects for select to authenticated
  using (bucket_id = 'unipass-avatars' and unipass_private.chat_partner_avatar(name));

commit;
