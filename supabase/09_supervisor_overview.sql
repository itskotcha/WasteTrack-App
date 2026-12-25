-- WasteTrack: ภาพรวมวันนี้ของหัวหน้าฝ่าย (S2)
-- รันหลัง 21 (ใช้ collection_rounds.trial และ truck_incidents) · รันซ้ำได้
--
-- ยังไม่มีตารางรถ (ทะเบียน) — "รถวันนี้" จึงแสดงตามรอบเก็บของวันนั้น (เส้นทาง + มือถือประจำรถ)
-- เรียกได้เฉพาะบัญชีหัวหน้าฝ่าย / ผู้ดูแลระบบ (ตรวจด้วย is_supervisor())

create or replace function public.supervisor_overview(p_date date default null)
returns json
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  d date := coalesce(p_date, (now() at time zone 'Asia/Bangkok')::date);
  res json;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;

  with rounds as (
    select cr.*, r.code as route_code, r.name as route_name
    from public.collection_rounds cr
    join public.routes r on r.id = cr.route_id
    where (cr.started_at at time zone 'Asia/Bangkok')::date = d
      and not cr.trial   -- รอบเส้นทางทดลองไม่นับ (คอลัมน์จาก 20)
  ),
  per_round as (
    select ro.id, ro.route_code, ro.route_name, ro.device_id, ro.started_at, ro.ended_at,
      (select count(*) from public.bins b where b.route_id = ro.route_id and b.active) as total,
      (select count(*) from public.round_bin_status s where s.round_id = ro.id and s.status = 'collected') as collected,
      (select count(*) from public.round_bin_status s where s.round_id = ro.id and s.status = 'skipped') as skipped,
      (select count(*) from public.round_bin_status s where s.round_id = ro.id and s.status = 'failed') as failed,
      t.lat as truck_lat, t.lng as truck_lng, t.recorded_at as truck_at,
      greatest(t.recorded_at, (select max(s.created_at) from public.round_bin_status s where s.round_id = ro.id)) as last_seen
    from rounds ro
    left join lateral (
      select tl.lat, tl.lng, tl.recorded_at from public.truck_locations tl
      where tl.round_id = ro.id order by tl.recorded_at desc limit 1
    ) t on true
  ),
  map_bins as (
    select b.id, b.seq, b.lat, b.lng, coalesce(s.status, 'pending') as status
    from rounds ro
    join public.bins b on b.route_id = ro.route_id and b.active
    left join public.round_bin_status s on s.round_id = ro.id and s.bin_id = b.id
  )
  select json_build_object(
    'date', d,
    'updated_at', (select max(last_seen) from per_round),
    'rounds', coalesce((select json_agg(json_build_object(
        'id', id, 'route_code', route_code, 'route_name', route_name, 'device_id', device_id,
        'started_at', started_at, 'ended_at', ended_at,
        'total', total, 'collected', collected, 'skipped', skipped, 'failed', failed,
        'truck', case when truck_at is null then null
                 else json_build_object('lat', truck_lat, 'lng', truck_lng, 'recorded_at', truck_at) end,
        'last_seen', last_seen
      ) order by started_at) from per_round), '[]'::json),
    'bins', coalesce((select json_agg(json_build_object(
        'id', id, 'seq', seq, 'lat', lat, 'lng', lng, 'status', status)) from map_bins), '[]'::json),
    'failed_total', (select coalesce(sum(failed), 0) from per_round),
    'top_failed_reason', (
      select s.reason from public.round_bin_status s
      where s.round_id in (select id from rounds) and s.status = 'failed' and s.reason is not null
      group by s.reason order by count(*) desc limit 1),
    'pending_requests', (select count(*) from public.bin_location_requests where status = 'pending'),
    'oldest_request_at', (select min(created_at) from public.bin_location_requests where status = 'pending'),
    'new_complaints', (select count(*) from public.complaints where status = 'new'),
    -- เหตุขัดข้องจากรถวันนี้ (ตาราง truck_incidents จาก 21) ยังไม่ได้รับทราบขึ้นก่อน
    'incidents', coalesce((select json_agg(json_build_object(
        'id', i.id, 'plate', v.plate, 'kind', i.kind, 'note', i.note, 'near_bin', i.near_bin,
        'lat', i.lat, 'lng', i.lng, 'pause', i.pause, 'resumed_at', i.resumed_at,
        'created_at', i.created_at, 'acknowledged_at', i.acknowledged_at
      ) order by i.acknowledged_at is not null, i.created_at desc)
      from public.truck_incidents i left join public.vehicles v on v.id = i.vehicle_id
      where (i.created_at at time zone 'Asia/Bangkok')::date = d), '[]'::json)
  ) into res;
  return res;
end;
$$;

revoke all on function public.supervisor_overview(date) from public;
grant execute on function public.supervisor_overview(date) to authenticated;
