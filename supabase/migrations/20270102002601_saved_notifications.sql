-- #26. Nếu chưa có #23, chạy lại riêng file này sau khi có saved_listings.
begin;

create or replace function unipass_private.notify_saved_listing() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  event_type text;
  message_text text;
begin
  -- Không lưu tiêu đề vào lịch sử vì tin có thể bị ẩn hoặc gỡ về sau.
  if new.is_hidden_by_admin then
    return new;
  elsif new.sale_status = 'sold' and old.sale_status <> 'sold' then
    event_type := 'sold';
    message_text := 'Một món đồ bạn đã lưu vừa được bán.';
  elsif new.post_type = 'sell' and new.sale_status = 'active' and new.price < old.price then
    event_type := 'price_drop';
    message_text := 'Một tin bạn đã lưu vừa giảm giá.';
  else
    return new;
  end if;

  insert into public.notifications(recipient_id, type, content, listing_id)
    select s.user_id, event_type, message_text, new.id
    from public.saved_listings s
    where s.listing_id = new.id and s.user_id <> new.owner_id;
  return new;
exception when others then
  -- Lỗi thông báo không được hủy cập nhật giá hoặc trạng thái của người bán.
  raise warning 'notify_saved_listing: %', sqlstate;
  return new;
end $$;

revoke all on function unipass_private.notify_saved_listing() from public, anon, authenticated;

do $$
begin
  if to_regclass('public.saved_listings') is not null then
    create or replace trigger notify_saved_listing after update of sale_status, price on public.listings
      for each row when (old.sale_status is distinct from new.sale_status or new.price < old.price)
      execute function unipass_private.notify_saved_listing();
  else
    raise notice 'Chưa có #23. Chạy lại riêng 20270102002601_saved_notifications.sql sau khi có saved_listings.';
  end if;
end $$;

commit;
