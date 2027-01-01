-- UniPass #23. Chạy sau #8. Tổng lượt xem dùng RPC của #20 khi đã có.
begin;

create table public.saved_listings (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, listing_id)
);
create index saved_listings_by_listing on public.saved_listings(listing_id);

alter table public.saved_listings enable row level security;
revoke all on public.saved_listings from public, anon, authenticated;
grant select, delete, insert (user_id, listing_id) on public.saved_listings to authenticated;

-- Không phụ thuộc vào quyền đọc tin gốc khi xem hoặc bỏ lưu:
-- tin bị gỡ mềm, bị ẩn hoặc đã bán vẫn còn trong danh sách của người lưu.
create policy saved_listings_read on public.saved_listings for select to authenticated
  using (user_id = (select auth.uid()));
create policy saved_listings_delete on public.saved_listings for delete to authenticated
  using (user_id = (select auth.uid()));
create policy saved_listings_insert on public.saved_listings for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and (select unipass_private.active_role()) = 'student'
    and exists (
      select 1 from public.listings l
      where l.id = listing_id and l.owner_id <> (select auth.uid())
        and l.sale_status = 'active' and not l.is_hidden_by_admin
    )
  );

-- Cần quyền chủ hàm để đếm lượt người khác lưu tin mà không mở RLS.
-- Không nhận ID từ client, luôn lọc theo phiên và chỉ trả số tổng hợp.
create function public.personal_stats()
returns table (
  active_count bigint, reserved_count bigint, sold_count bigint, gifted_count bigint,
  total_views bigint, saved_count bigint, conversation_count bigint
)
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  views bigint;
begin
  if me is null or unipass_private.active_role() is distinct from 'student' then
    raise insufficient_privilege;
  end if;

  -- Khi #20 chưa được triển khai, trả NULL để phân biệt với đúng 0 lượt xem.
  if to_regprocedure('public.owner_total_listing_views(uuid)') is not null then
    views := public.owner_total_listing_views(me);
  end if;

  -- Các bộ đếm trạng thái khớp Tin của tôi. Đã tặng là tập con của đã bán.
  return query
    select count(*) filter (where l.sale_status = 'active'),
           count(*) filter (where l.sale_status = 'reserved'),
           count(*) filter (where l.sale_status = 'sold'),
           count(*) filter (where l.sale_status = 'sold' and l.post_type = 'sell' and l.price = 0),
           views,
           (select count(*) from public.saved_listings s
            join public.listings mine on mine.id = s.listing_id
            where mine.owner_id = me and mine.sale_status <> 'removed' and s.user_id <> me),
           (select count(*) from public.conversations c where me in (c.buyer_id, c.seller_id))
    from public.listings l where l.owner_id = me;
end $$;

revoke all on function public.personal_stats() from public, anon, authenticated;
grant execute on function public.personal_stats() to authenticated;
commit;
