-- M2 · ข้อมูลเส้นทางในเครื่อง: ชุดข้อมูลที่มือถือประจำรถเก็บไว้ใช้ตอนไม่มีสัญญาณ
-- ค่าตั้ง (S12) + เส้นทางและจุดที่ใช้งาน + ตารางงาน 14 วันข้างหน้าของรถคันนี้
-- เรียกได้เฉพาะเครื่องที่ผูกกับรถอยู่

create or replace function public.truck_bundle(p_device_id text)
returns json language plpgsql security definer set search_path = public as $$
declare v public.vehicles;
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
    'schedule', public.schedule_range((now() at time zone 'Asia/Bangkok')::date,
                                      (now() at time zone 'Asia/Bangkok')::date + 13),
    'generated_at', now()
  );
end;
$$;

revoke all on function public.truck_bundle(text) from public;
grant execute on function public.truck_bundle(text) to anon, authenticated;
