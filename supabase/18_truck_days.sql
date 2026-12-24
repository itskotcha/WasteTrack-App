-- M3 งานวันนี้ / M13 เลือกวันปฏิบัติงาน
-- รอบเก็บรู้ว่าเป็นของรถคันไหน วันทำงานไหน และถ้าทำแทนวันอื่น (เช่น ชดเชยวันหยุดราชการ) ทำแทนวันไหน เพราะอะไร

alter table public.collection_rounds
  add column if not exists vehicle_id    uuid references public.vehicles(id) on delete set null,
  add column if not exists work_date     date,
  add column if not exists makeup_for    date,
  add column if not exists makeup_reason text;

-- ชุดข้อมูลของรถ: ตารางงานย้อนหลัง 7 วันถึง 13 วันข้างหน้า + ความคืบหน้าของรอบที่เก็บไปแล้ว
create or replace function public.truck_bundle(p_device_id text)
returns json language plpgsql security definer set search_path = public as $$
declare
  v public.vehicles;
  today date := (now() at time zone 'Asia/Bangkok')::date;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then
    raise exception 'เครื่องนี้ยังไม่ได้ผูกกับรถ หรือหัวหน้างานยกเลิกแล้ว' using errcode = '42501';
  end if;
  return json_build_object(
    'vehicle', json_build_object('id', v.id, 'plate', v.plate),
    'settings', (select data from public.app_settings limit 1),
    'routes', (
      select coalesce(json_agg(json_build_object(
        'code', r.code, 'name', r.name, 'villages', r.villages,
        'bins', (
          select coalesce(json_agg(json_build_object(
              'id', b.id, 'code', b.code, 'seq', b.seq, 'lat', b.lat, 'lng', b.lng,
              'has_bin', b.has_bin, 'note', b.note,
              'village_moo', coalesce(b.village_moo, b.village_moo_guess)
            ) order by b.seq), '[]'::json)
          from public.bins b
          where b.route_id = r.id and b.deleted_at is null and b.active)
      ) order by r.code), '[]'::json)
      from public.routes r),
    'schedule', public.schedule_range(today - 7, today + 13),
    -- รอบล่าสุดของแต่ละ (วันที่นับเป็นงาน, เส้นทาง) ใน 7 วันที่ผ่านมา
    'progress', (
      select coalesce(json_agg(json_build_object(
          'day', x.day, 'route', x.route, 'total', x.total,
          'collected', x.collected, 'failed', x.failed, 'skipped', x.skipped,
          'ended', x.ended, 'makeup_on', x.makeup_on)), '[]'::json)
      from (
        select distinct on (d.day, r.code)
          d.day, r.code as route,
          (select count(*) from public.bins b where b.route_id = r.id and b.deleted_at is null and b.active) as total,
          (select count(*) from public.round_bin_status s where s.round_id = cr.id and s.status = 'collected') as collected,
          (select count(*) from public.round_bin_status s where s.round_id = cr.id and s.status = 'failed') as failed,
          (select count(*) from public.round_bin_status s where s.round_id = cr.id and s.status = 'skipped') as skipped,
          cr.ended_at is not null as ended,
          case when cr.makeup_for is not null then coalesce(cr.work_date, (cr.started_at at time zone 'Asia/Bangkok')::date) end as makeup_on
        from public.collection_rounds cr
        join public.routes r on r.id = cr.route_id
        cross join lateral (select coalesce(cr.makeup_for, cr.work_date,
                                            (cr.started_at at time zone 'Asia/Bangkok')::date) as day) d
        where d.day between today - 7 and today
        order by d.day, r.code, cr.started_at desc
      ) x),
    'generated_at', now()
  );
end;
$$;
