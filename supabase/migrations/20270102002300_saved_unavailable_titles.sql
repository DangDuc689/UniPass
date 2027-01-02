-- #23: Chỉ bổ sung tiêu đề cho tin người dùng đã lưu nhưng không còn mở được.
begin;

create function public.saved_unavailable_titles(target_ids uuid[])
returns table(listing_id uuid, title text)
language sql stable security definer set search_path = '' as $$
  select s.listing_id, l.title
  from public.saved_listings s
  join public.listings l on l.id = s.listing_id
  where s.user_id = (select auth.uid())
    and (select unipass_private.active_role()) = 'student'
    and s.listing_id = any(target_ids)
    and l.sale_status in ('sold', 'reserved')
    and not l.is_hidden_by_admin;
$$;

revoke all on function public.saved_unavailable_titles(uuid[]) from public, anon, authenticated;
grant execute on function public.saved_unavailable_titles(uuid[]) to authenticated;

commit;
