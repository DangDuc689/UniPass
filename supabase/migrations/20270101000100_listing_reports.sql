-- #22. Dùng quyền, tin và thao tác ẩn của #8.
begin;

create table public.listing_reports (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id),
  reporter_id uuid not null default auth.uid() references public.profiles(id),
  reason text not null check (reason in
    ('fraud','prohibited','wrong_category','spam','inappropriate','other')),
  note text check (char_length(note) <= 500),
  status text not null default 'pending' check (status in ('pending','resolved','dismissed')),
  created_at timestamptz not null default now(),
  processed_by uuid references public.profiles(id),
  processed_at timestamptz,
  check (case when status = 'pending'
    then processed_by is null and processed_at is null
    else processed_by is not null and processed_at is not null end)
);

-- Vẫn chặn trùng nếu hai thiết bị gửi cùng lúc.
create unique index listing_reports_one_pending on public.listing_reports(listing_id, reporter_id)
  where status = 'pending';
create index listing_reports_queue on public.listing_reports(status, created_at desc);
create index listing_reports_reporter on public.listing_reports(reporter_id);

alter table public.listing_reports enable row level security;
revoke all on public.listing_reports from public, anon, authenticated;
grant select on public.listing_reports to authenticated;
create policy reports_read on public.listing_reports for select to authenticated using (
  (select unipass_private.active_role()) = 'admin' or
  ((select unipass_private.active_role()) = 'student' and reporter_id = (select auth.uid()))
);

-- Chỉ ghi qua RPC. Không nhận người gửi, trạng thái hay thời gian từ máy khách.
create function public.submit_listing_report(target_id uuid, report_reason text, report_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'student' then
    raise insufficient_privilege;
  end if;
  -- Khóa đọc đến cuối giao dịch để việc gửi và xử lý cùng tin không vượt nhau.
  perform 1 from public.listings
    where id = target_id and owner_id <> auth.uid()
      and sale_status = 'active' and not is_hidden_by_admin for share;
  if not found then raise insufficient_privilege; end if;

  insert into public.listing_reports(listing_id, reason, note)
    values (target_id, report_reason, nullif(btrim(report_note), ''));
end $$;

create function public.admin_report_groups(report_status text, since_time timestamptz default null,
                                          target_id uuid default null)
returns table(id uuid, title text, owner_name text, sale_status text,
              is_hidden_by_admin boolean, cover_path text, reports jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return query
    select l.id, l.title, p.display_name, l.sale_status, l.is_hidden_by_admin, l.image_paths[1],
           jsonb_agg(jsonb_build_object('reason', r.reason, 'note', r.note)
                     order by r.created_at desc, r.id)
    from public.listing_reports r
    join public.listings l on l.id = r.listing_id
    join public.profiles p on p.id = l.owner_id
    where r.status = report_status and (target_id is null or r.listing_id = target_id)
      and (since_time is null or coalesce(r.processed_at, r.created_at) >= since_time)
    group by l.id, p.display_name
    order by max(coalesce(r.processed_at, r.created_at)) desc, l.id;
end $$;

create function public.admin_process_reports(target_id uuid, hide_listing boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  if hide_listing is null then raise invalid_parameter_value; end if;
  perform 1 from public.listings where id = target_id for update;
  update public.listing_reports
    set status = case when hide_listing then 'resolved' else 'dismissed' end,
        processed_by = auth.uid(), processed_at = now()
    where listing_id = target_id and status = 'pending';
  -- Nếu Admin khác vừa đóng nhóm, không được ẩn tin theo danh sách cũ.
  if not found then raise no_data_found; end if;
  if hide_listing then perform public.admin_set_hidden(target_id, true); end if;
end $$;

revoke all on function public.submit_listing_report(uuid,text,text),
  public.admin_report_groups(text,timestamptz,uuid), public.admin_process_reports(uuid,boolean)
  from public, anon, authenticated;
grant execute on function public.submit_listing_report(uuid,text,text),
  public.admin_report_groups(text,timestamptz,uuid), public.admin_process_reports(uuid,boolean)
  to authenticated;

commit;
