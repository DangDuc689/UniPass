-- #26. Chạy sau #8 và #22. Chưa cần bảng lưu tin hoặc hàm so khớp.
begin;

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in
    ('match', 'sold', 'price_drop', 'hidden', 'restored', 'report_processed')),
  content text not null,
  listing_id uuid references public.listings(id) on delete set null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index notifications_history on public.notifications(recipient_id, created_at desc, id desc);
create index notifications_unread on public.notifications(recipient_id) where not is_read;

alter table public.notifications enable row level security;
revoke all on public.notifications from public, anon, authenticated;
grant select, update (is_read) on public.notifications to authenticated;

create policy notifications_read on public.notifications for select to authenticated
  using (recipient_id = (select auth.uid())
    and (select unipass_private.active_role()) = 'student');

-- USING chọn dòng của mình. WITH CHECK không cho ghi ngược về chưa đọc.
create policy notifications_mark_read on public.notifications for update to authenticated
  using (recipient_id = (select auth.uid())
    and (select unipass_private.active_role()) = 'student')
  with check (recipient_id = (select auth.uid()) and is_read is true);

-- Chỉ xử lý lỗi của bước ghi thông báo để không làm hỏng thao tác quản trị.
create function unipass_private.notify_listing_visibility() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications(recipient_id, type, content, listing_id)
  values (new.owner_id,
    case when new.is_hidden_by_admin then 'hidden' else 'restored' end,
    case when new.is_hidden_by_admin
      then 'Quản trị viên đã ẩn tin “' || new.title || '”.'
      else 'Quản trị viên đã hiện lại tin “' || new.title || '”.'
    end, new.id);
  return new;
exception when others then
  raise warning 'notify_listing_visibility: %', sqlstate;
  return new;
end $$;

revoke all on function unipass_private.notify_listing_visibility() from public, anon, authenticated;
create trigger notify_listing_visibility after update of is_hidden_by_admin on public.listings
  for each row when (old.is_hidden_by_admin is distinct from new.is_hidden_by_admin)
  execute function unipass_private.notify_listing_visibility();

-- #22 có thể xử lý nhiều báo cáo cùng lúc. Mỗi người gửi nhận kết quả của mình.
create function unipass_private.notify_report_processed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications(recipient_id, type, content, listing_id)
  values (new.reporter_id, 'report_processed',
    case when new.status = 'resolved'
      then 'Quản trị viên đã xử lý báo cáo của bạn và ẩn tin.'
      else 'Quản trị viên đã xem xét và bác bỏ báo cáo của bạn.'
    end, new.listing_id);
  return new;
exception when others then
  raise warning 'notify_report_processed: %', sqlstate;
  return new;
end $$;

revoke all on function unipass_private.notify_report_processed() from public, anon, authenticated;
create trigger notify_report_processed after update of status on public.listing_reports
  for each row when (old.status = 'pending' and new.status in ('resolved', 'dismissed'))
  execute function unipass_private.notify_report_processed();

alter publication supabase_realtime add table public.notifications;
commit;
