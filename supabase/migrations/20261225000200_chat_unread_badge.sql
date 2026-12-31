-- UniPass #6 (bổ sung badge số tin chưa đọc). Chạy sau 20261225000100_chat_realtime.sql.
-- Không sửa RLS gốc của profiles, listings, conversations, messages.
begin;

create table if not exists public.conversation_reads (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  last_read_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create index if not exists conversation_reads_user
  on public.conversation_reads(user_id);

alter table public.conversation_reads enable row level security;
revoke all on public.conversation_reads from public, anon, authenticated;
grant select on public.conversation_reads to authenticated;

create policy conversation_reads_own on public.conversation_reads
  for select to authenticated
  using (
    (select unipass_private.active_role()) = 'student'
    and user_id = (select auth.uid())
  );

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'conversation_reads'
  ) then
    alter publication supabase_realtime add table public.conversation_reads;
  end if;
end $$;

drop function public.chat_conversations();
drop function public.chat_conversation_by_id(uuid);

-- Trả về danh sách hội thoại của sinh viên đang đăng nhập kèm số tin nhắn chưa đọc.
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
  last_message_at timestamptz,
  unread_count bigint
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
    lm.created_at,
    (
      select count(*)
      from public.messages m
      where m.conversation_id = c.id
        and m.sender_id <> v_uid
        and m.created_at > coalesce(cr.last_read_at, '-infinity'::timestamptz)
    )
  from public.conversations c
  join public.listings l on l.id = c.listing_id
  join public.profiles p on p.id = case
    when c.buyer_id = v_uid then c.seller_id
    else c.buyer_id
  end
  left join public.conversation_reads cr
    on cr.conversation_id = c.id and cr.user_id = v_uid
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

-- Trả về siêu dữ liệu một hội thoại cụ thể kèm số tin nhắn chưa đọc nếu người gọi tham gia.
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
  last_message_at timestamptz,
  unread_count bigint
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
    lm.created_at,
    (
      select count(*)
      from public.messages m
      where m.conversation_id = c.id
        and m.sender_id <> v_uid
        and m.created_at > coalesce(cr.last_read_at, '-infinity'::timestamptz)
    )
  from public.conversations c
  join public.listings l on l.id = c.listing_id
  join public.profiles p on p.id = case
    when c.buyer_id = v_uid then c.seller_id
    else c.buyer_id
  end
  left join public.conversation_reads cr
    on cr.conversation_id = c.id and cr.user_id = v_uid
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

-- Đánh dấu hội thoại đã đọc tới thời điểm mới nhất giữa hiện tại và tin nhắn cuối.
create function public.mark_conversation_read(target_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_read_at timestamptz;
begin
  if unipass_private.active_role() is distinct from 'student' or v_uid is null then
    raise insufficient_privilege;
  end if;

  if not exists (
    select 1 from public.conversations c
    where c.id = target_conversation_id
      and v_uid in (c.buyer_id, c.seller_id)
  ) then
    raise insufficient_privilege;
  end if;

  v_read_at := greatest(
    now(),
    coalesce(
      (
        select max(m.created_at)
        from public.messages m
        where m.conversation_id = target_conversation_id
      ),
      now()
    )
  );

  insert into public.conversation_reads (conversation_id, user_id, last_read_at)
  values (target_conversation_id, v_uid, v_read_at)
  on conflict (conversation_id, user_id) do update
    set last_read_at = greatest(
      public.conversation_reads.last_read_at,
      excluded.last_read_at
    );
end $$;

revoke all on function public.chat_conversations(),
  public.chat_conversation_by_id(uuid),
  public.mark_conversation_read(uuid)
  from public, anon, authenticated;
grant execute on function public.chat_conversations(),
  public.chat_conversation_by_id(uuid),
  public.mark_conversation_read(uuid)
  to authenticated;

commit;
