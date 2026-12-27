-- UniPass #8. Chạy sau profiles (#1). Trên dự án dùng #2, chạy #2 trước #8.
-- Dừng cả giao dịch nếu bảng đã tồn tại để nhóm đối chiếu cấu trúc.
begin;

create schema unipass_private;
revoke all on schema unipass_private from public, anon, authenticated;
grant usage on schema unipass_private to authenticated;

-- Kiểm tra hồ sơ mỗi câu lệnh để khóa có hiệu lực cả với phiên đã đăng nhập.
create function unipass_private.active_role() returns text
language sql stable security definer set search_path = '' as $$
  select p.role from public.profiles p
  where p.id = auth.uid() and not p.is_locked
    and coalesce(auth.jwt() ->> 'is_anonymous', 'false') = 'false'
$$;
revoke all on function unipass_private.active_role() from public, anon, authenticated;
grant execute on function unipass_private.active_role() to authenticated;

create table public.categories (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9_-]{0,39}$'),
  label text not null check (char_length(label) between 1 and 60 and label ~ '[^[:space:]]'),
  is_hidden boolean not null default false
);

insert into public.categories(id, label, is_hidden) values
  ('textbooks','Giáo trình',false), ('electronics','Đồ điện tử',false),
  ('household','Đồ gia dụng',false), ('study_supplies','Dụng cụ học tập',false),
  ('fashion','Thời trang',true), ('vehicles','Xe cộ',false), ('other','Khác',false)
on conflict (id) do nothing;

-- Đường dẫn ảnh riêng cho mỗi tin, không lưu URL tạm thời.
create function unipass_private.valid_paths(paths text[], owner_id uuid, listing_id uuid)
returns boolean language sql immutable set search_path = '' as $$
  select cardinality(paths) > 0 and array_ndims(paths) = 1 and array_lower(paths, 1) = 1
    and not exists (
      select 1 from unnest(paths) f
      where f is null or f !~ ('^' || owner_id || '/' || listing_id ||
        '/[a-zA-Z0-9_-]+[.](jpg|jpeg|png|webp)$')
    )
$$;
revoke all on function unipass_private.valid_paths(text[],uuid,uuid) from public, anon, authenticated;
grant execute on function unipass_private.valid_paths(text[],uuid,uuid) to authenticated;

create table public.listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references public.profiles(id),
  title text not null check (title ~ '[^[:space:]]'),
  category_id text not null references public.categories(id),
  post_type text not null default 'sell' check (post_type in ('sell','buy')),
  price bigint not null check (price >= 0),
  condition text not null check (condition in ('brand_new','like_new','good','fair','used')),
  description text not null check (description ~ '[^[:space:]]'),
  image_paths text[] not null,
  sale_status text not null default 'active' check (sale_status in ('active','reserved','sold','removed')),
  is_hidden_by_admin boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (unipass_private.valid_paths(image_paths, owner_id, id)),
  unique (id, owner_id)
);
create index listings_owner on public.listings(owner_id);
create index listings_category on public.listings(category_id);

-- Chỉ kiểm tra danh mục khi tạo hoặc chuyển sang mã khác. Tin cũ vẫn sửa được
-- sau khi danh mục bị ẩn. Admin kiểm duyệt không tác động đến sale_status.
create function unipass_private.check_listing() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' or new.category_id is distinct from old.category_id then
    if not exists (select 1 from public.categories where id = new.category_id and not is_hidden) then
      raise exception 'Danh mục không còn hiển thị.' using errcode = '23514';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
revoke all on function unipass_private.check_listing() from public, anon, authenticated;
create trigger check_listing before insert or update on public.listings
  for each row execute function unipass_private.check_listing();

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null,
  buyer_id uuid not null default auth.uid() references public.profiles(id),
  seller_id uuid not null,
  created_at timestamptz not null default now(),
  foreign key (listing_id, seller_id) references public.listings(id, owner_id),
  check (buyer_id <> seller_id),
  unique (listing_id, buyer_id)
);
create index conversations_buyer on public.conversations(buyer_id);
create index conversations_seller on public.conversations(seller_id);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id),
  sender_id uuid not null default auth.uid() references public.profiles(id),
  body text not null check (body ~ '[^[:space:]]'),
  created_at timestamptz not null default now()
);
create index messages_history on public.messages(conversation_id,created_at);

alter table public.categories enable row level security;
alter table public.listings enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
revoke all on public.categories, public.listings, public.conversations, public.messages
  from public, anon, authenticated;
grant select on public.categories, public.listings, public.conversations, public.messages to authenticated;
grant insert (id, label, is_hidden), update (label, is_hidden) on public.categories to authenticated;
grant insert (id, owner_id, title, category_id, post_type, price, condition, description, image_paths),
  update (title, category_id, post_type, price, condition, description, image_paths, sale_status)
  on public.listings to authenticated;
grant insert (listing_id, buyer_id, seller_id) on public.conversations to authenticated;
grant insert (conversation_id, sender_id, body) on public.messages to authenticated;

create policy categories_read on public.categories for select to authenticated using (
  (select unipass_private.active_role()) = 'admin' or
  ((select unipass_private.active_role()) = 'student' and not is_hidden)
);
create policy categories_create on public.categories for insert to authenticated
  with check ((select unipass_private.active_role()) = 'admin');
create policy categories_edit on public.categories for update to authenticated
  using ((select unipass_private.active_role()) = 'admin')
  with check ((select unipass_private.active_role()) = 'admin');

create policy listings_read on public.listings for select to authenticated using (
  (select unipass_private.active_role()) = 'admin' or
  ((select unipass_private.active_role()) = 'student' and (
    owner_id = (select auth.uid()) or (not is_hidden_by_admin and sale_status = 'active')
  ))
);
create policy listings_create on public.listings for insert to authenticated with check (
  (select unipass_private.active_role()) = 'student' and owner_id = (select auth.uid())
);
-- Gỡ mềm để giữ lịch sử hội thoại. Client không có quyền DELETE hoặc đổi chủ.
create policy listings_edit on public.listings for update to authenticated
  using ((select unipass_private.active_role()) = 'student'
         and owner_id = (select auth.uid()) and sale_status <> 'removed')
  with check ((select unipass_private.active_role()) = 'student' and owner_id = (select auth.uid()));

create policy chat_read on public.conversations for select to authenticated using (
  (select unipass_private.active_role()) = 'student' and (select auth.uid()) in (buyer_id,seller_id)
);
create policy chat_start on public.conversations for insert to authenticated with check (
  (select unipass_private.active_role()) = 'student' and buyer_id = (select auth.uid())
  and exists (select 1 from public.listings l where l.id = listing_id and l.owner_id = seller_id
              and not l.is_hidden_by_admin and l.sale_status = 'active')
);
-- Truy vấn con áp dụng RLS của conversations, kể cả khi người gọi biết UUID.
create policy messages_read on public.messages for select to authenticated using (
  exists (select 1 from public.conversations c where c.id = conversation_id)
);
create policy messages_send on public.messages for insert to authenticated with check (
  sender_id = (select auth.uid()) and
  exists (select 1 from public.conversations c where c.id = conversation_id)
);

-- RPC quản trị giới hạn cột trả về và thao tác. Không cấp quyền đọc auth.users.
create function public.admin_students()
returns table(id uuid, display_name text, email text, avatar_url text, is_locked boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return query select p.id, p.display_name, u.email::text, p.avatar_url, p.is_locked
    from public.profiles p join auth.users u on u.id = p.id
    where p.role = 'student' order by p.display_name, p.id;
end $$;

create function public.admin_listings()
returns table(id uuid, title text, owner_name text, sale_status text,
              is_hidden_by_admin boolean, cover_path text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return query select l.id, l.title, p.display_name, l.sale_status,
                      l.is_hidden_by_admin, l.image_paths[1]
    from public.listings l join public.profiles p on p.id = l.owner_id
    where l.sale_status <> 'removed' order by l.created_at desc, l.id;
end $$;

create function public.admin_set_locked(target_id uuid, locked boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  update public.profiles set is_locked = locked where id = target_id and role = 'student';
  if not found then raise no_data_found; end if;
end $$;

create function public.admin_set_hidden(target_id uuid, hidden boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  update public.listings set is_hidden_by_admin = hidden
    where id = target_id and sale_status <> 'removed';
  if not found then raise no_data_found; end if;
end $$;

revoke all on function public.admin_students(), public.admin_listings(),
  public.admin_set_locked(uuid,boolean), public.admin_set_hidden(uuid,boolean)
  from public, anon, authenticated;
grant execute on function public.admin_students(), public.admin_listings(),
  public.admin_set_locked(uuid,boolean), public.admin_set_hidden(uuid,boolean) to authenticated;
commit;
