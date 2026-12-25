-- WasteTrack: รายงานหัวหน้าฝ่าย (S8) และสรุปรายหมู่บ้าน (S18)
-- รันหลัง 12 · รันซ้ำได้
--
-- จำนวนจุดที่ต้องเก็บต่อรอบ = จุดที่ใช้งานอยู่ของเส้นทางนั้น
-- หมู่ของจุด = หมู่ที่ยืนยันแล้ว ถ้ายังไม่ยืนยันใช้หมู่ที่คาดไว้

create or replace function public.supervisor_report(p_from date, p_to date, p_route text default null)
returns json language plpgsql stable security definer set search_path = public as $$
declare res json;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;

  with rounds as (
    select cr.id, cr.route_id, cr.started_at, cr.ended_at, r.code as route_code, r.name as route_name
    from public.collection_rounds cr
    join public.routes r on r.id = cr.route_id
    where (cr.started_at at time zone 'Asia/Bangkok')::date between p_from and p_to
      and (p_route is null or r.code = p_route)
      and not cr.trial   -- รอบเส้นทางทดลองไม่นับ (คอลัมน์จาก 20)
  ),
  expected as (   -- ทุกจุดที่ต้องเก็บในแต่ละรอบ
    select ro.id as round_id, ro.route_code, b.id as bin_id, b.lat, b.lng,
           coalesce(b.village_moo, b.village_moo_guess) as moo
    from rounds ro
    join public.bins b on b.route_id = ro.route_id and b.active and b.deleted_at is null
  ),
  st as (
    select e.*, coalesce(s.status, 'pending') as status, s.reason
    from expected e
    left join public.round_bin_status s on s.round_id = e.round_id and s.bin_id = e.bin_id
  ),
  per_route as (
    select ro.route_code, min(ro.route_name) as route_name, count(distinct ro.id) as rounds,
      avg(extract(epoch from ro.ended_at - ro.started_at) / 60) filter (where ro.ended_at is not null) as avg_minutes,
      (select count(*) from st where st.route_code = ro.route_code) as expected,
      (select count(*) from st where st.route_code = ro.route_code and st.status = 'collected') as collected
    from rounds ro group by ro.route_code
  ),
  reasons as (
    select coalesce(nullif(trim(reason), ''), case status when 'skipped' then 'ข้าม (ไม่ระบุเหตุผล)' else 'ไม่ระบุเหตุผล' end) as reason,
           count(*) as n
    from st where status in ('failed', 'skipped') group by 1
  ),
  villages as (
    select moo, count(*) as expected, count(*) filter (where status = 'collected') as collected,
           avg(lat) as lat, avg(lng) as lng
    from st where moo is not null group by moo
  ),
  complaints_v as (
    select village_no as moo, count(*) as n
    from public.complaints
    where (created_at at time zone 'Asia/Bangkok')::date between p_from and p_to and village_no is not null
    group by village_no
  ),
  reqs as (
    select count(*) as n,
           avg(public.st_distance_m(old_lat, old_lng, coalesce(approved_lat, lat), coalesce(approved_lng, lng))) as avg_m
    from public.bin_location_requests q
    where q.status = 'approved' and (q.decided_at at time zone 'Asia/Bangkok')::date between p_from and p_to
      and (p_route is null or q.bin_id in (select b.id from public.bins b join public.routes r on r.id = b.route_id where r.code = p_route))
  )
  select json_build_object(
    'from', p_from, 'to', p_to, 'route', p_route,
    'rounds', (select count(*) from rounds),
    'rounds_ended', (select count(*) from rounds where ended_at is not null),
    'avg_minutes', (select avg(extract(epoch from ended_at - started_at) / 60) from rounds where ended_at is not null),
    'expected', (select count(*) from st),
    'collected', (select count(*) from st where status = 'collected'),
    'skipped', (select count(*) from st where status = 'skipped'),
    'failed', (select count(*) from st where status = 'failed'),
    'requests_approved', (select n from reqs),
    'avg_pin_error_m', (select avg_m from reqs),
    'reasons', coalesce((select json_agg(json_build_object('reason', reason, 'n', n) order by n desc) from reasons), '[]'::json),
    'per_route', coalesce((select json_agg(json_build_object(
        'code', route_code, 'name', route_name, 'rounds', rounds, 'avg_minutes', avg_minutes,
        'expected', expected, 'collected', collected) order by route_code) from per_route), '[]'::json),
    'villages', coalesce((select json_agg(json_build_object(
        'moo', v.moo, 'name', vn.name, 'expected', v.expected, 'collected', v.collected,
        'lat', v.lat, 'lng', v.lng, 'complaints', coalesce(c.n, 0))
        order by (v.collected::float / nullif(v.expected, 0)) nulls first)
      from villages v
      left join complaints_v c on c.moo = v.moo
      left join public.villages vn on vn.moo = v.moo), '[]'::json),
    'round_rows', coalesce((select json_agg(json_build_object(
        'route', ro.route_code, 'started_at', ro.started_at, 'ended_at', ro.ended_at,
        'expected', (select count(*) from st where st.round_id = ro.id),
        'collected', (select count(*) from st where st.round_id = ro.id and st.status = 'collected'),
        'skipped', (select count(*) from st where st.round_id = ro.id and st.status = 'skipped'),
        'failed', (select count(*) from st where st.round_id = ro.id and st.status = 'failed'))
        order by ro.started_at) from rounds ro), '[]'::json)
  ) into res;
  return res;
end;
$$;

revoke all on function public.supervisor_report(date, date, text) from public;
grant execute on function public.supervisor_report(date, date, text) to authenticated;
