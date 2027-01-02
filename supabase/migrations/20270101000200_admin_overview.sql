-- #25. Áp dụng sau #8 và #22.
begin;

-- Một lần đọc, một mốc thời gian cho mọi số liệu và cả hai danh sách.
create function public.admin_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  cutoff timestamptz := now() - interval '168 hours';
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return (
    select jsonb_build_object(
      'since', cutoff,
      'listings', (select jsonb_build_object(
        'total', count(*),
        'visible', count(*) filter (where not is_hidden_by_admin),
        'hidden', count(*) filter (where is_hidden_by_admin),
        'recent', count(*) filter (where created_at >= cutoff),
        'free', count(*) filter (where post_type = 'sell' and price = 0)
      ) from public.listings where sale_status <> 'removed'),
      'reports', (select jsonb_build_object(
        'pending', count(*) filter (where status = 'pending'),
        'resolved', count(*) filter (where status = 'resolved' and processed_at >= cutoff)
      ) from public.listing_reports),
      'students', (select jsonb_build_object(
        'total', count(*),
        'locked', count(*) filter (where is_locked),
        'recent', count(*) filter (where created_at >= cutoff)
      ) from public.profiles where role = 'student'),
      'latest_reports', (select coalesce(jsonb_agg(q order by q.created_at desc, q.id), '[]') from (
        select r.id, r.listing_id, l.title, r.reason, r.created_at
        from public.listing_reports r join public.listings l on l.id = r.listing_id
        where r.status = 'pending' order by r.created_at desc, r.id limit 5
      ) q),
      'latest_listings', (select coalesce(jsonb_agg(q order by q.created_at desc, q.id), '[]') from (
        select l.id, l.title, l.created_at, l.is_hidden_by_admin, l.image_paths[1] as cover_path,
               p.display_name as owner_name, l.sale_status
        from public.listings l join public.profiles p on p.id = l.owner_id
        where l.sale_status <> 'removed' order by l.created_at desc, l.id limit 5
      ) q)
    )
  );
end $$;

-- Hai tab chi tiết cần thêm bộ lọc 7 ngày và cho tặng. Giữ hợp đồng RPC cũ của #8.
create function public.admin_listing_rows()
returns table(id uuid, title text, owner_name text, sale_status text,
              is_hidden_by_admin boolean, cover_path text, is_recent boolean, is_free boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return query
    select a.*, l.created_at >= now() - interval '168 hours', l.post_type = 'sell' and l.price = 0
    from public.admin_listings() a join public.listings l on l.id = a.id
    order by l.created_at desc, l.id;
end $$;

create function public.admin_student_rows()
returns table(id uuid, display_name text, email text, avatar_url text, is_locked boolean, is_recent boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if unipass_private.active_role() is distinct from 'admin' then
    raise insufficient_privilege;
  end if;
  return query
    select a.*, p.created_at >= now() - interval '168 hours'
    from public.admin_students() a join public.profiles p on p.id = a.id
    order by a.display_name, a.id;
end $$;

revoke all on function public.admin_overview(), public.admin_listing_rows(), public.admin_student_rows()
  from public, anon, authenticated;
grant execute on function public.admin_overview(), public.admin_listing_rows(), public.admin_student_rows()
  to authenticated;

commit;
