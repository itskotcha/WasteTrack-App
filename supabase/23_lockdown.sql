-- WasteTrack: ปิดสิทธิ์แบบต้นแบบก่อนใช้งานจริง
-- รันหลัง 22 · รันซ้ำได้
--
-- หลังจากนี้ ข้อมูลรอบเก็บ เส้นทาง จุด และตำแหน่งรถ อ่าน/เขียนผ่านฟังก์ชันเท่านั้น
--   ประชาชน  → citizen_routes / citizen_route_status / submit_report
--   มือถือรถ → truck_* (ตรวจว่าเครื่องผูกกับรถอยู่)
--   หัวหน้างาน → supervisor_* / save_bin / review_location_request ฯลฯ (ตรวจ is_supervisor)
-- ตารางที่ยังอ่านตรงได้: app_settings, holidays, schedule_overrides, villages (อ่านอย่างเดียว ไม่มีข้อมูลส่วนตัว)

-- 1) ฟังก์ชันฝั่งประชาชนเดิมอ่านตารางตรง → ให้ทำงานด้วยสิทธิ์ของเจ้าของฟังก์ชัน
alter function public.citizen_routes() security definer set search_path = public;
alter function public.citizen_route_status(text) security definer set search_path = public;

-- 2) ฟังก์ชันอนุมัติคำขอย้ายหมุดรุ่นต้นแบบ (แทนที่ด้วย review_location_request แล้ว) ห้ามเรียกจากภายนอก
revoke all on function public.approve_location_request(uuid) from public, anon, authenticated;
revoke all on function public.reject_location_request(uuid) from public, anon, authenticated;
revoke all on function public.revert_location_request(uuid) from public, anon, authenticated;

-- 3) ลบนโยบาย "เปิดให้ทุกคน" ของต้นแบบ
drop policy if exists proto_bins_all on public.bins;
drop policy if exists proto_routes_all on public.routes;
drop policy if exists proto_rounds_all on public.collection_rounds;
drop policy if exists proto_events_all on public.collection_events;
drop policy if exists proto_truck_all on public.truck_locations;
drop policy if exists "prototype anon all" on public.bin_location_requests;

-- 4) ไม่ให้เขียนตารางตรงจากแอป (ทุกการเขียนผ่านฟังก์ชันที่ตรวจสิทธิ์แล้ว)
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- 5) view เดิมทำงานด้วยสิทธิ์เจ้าของ (ข้าม RLS) → ปิด
revoke all on public.round_bin_status from anon, authenticated;   -- ใช้ภายในฟังก์ชันเท่านั้น
create or replace view public.location_request_view as
 select q.id, q.bin_id, q.round_id, q.device_id, q.lat, q.lng, q.accuracy_m, q.old_lat, q.old_lng,
        q.status, q.created_at, q.decided_at,
        b.code as bin_code, b.seq as bin_seq, b.lat as cur_lat, b.lng as cur_lng,
        rt.code as route_code, rt.name as route_name,
        coalesce(b.village_moo, b.village_moo_guess) as village_moo,
        q.approved_lat, q.approved_lng
   from public.bin_location_requests q
   join public.bins b on b.id = q.bin_id
   join public.routes rt on rt.id = b.route_id
  where public.is_supervisor();                                     -- เฉพาะหัวหน้าฝ่าย
revoke all on public.location_request_view from anon;
grant select on public.location_request_view to authenticated;

-- 6) ตารางที่ไม่ต้องให้แอปอ่านตรง
revoke select on public.bins, public.routes, public.collection_rounds, public.collection_events,
                 public.truck_locations, public.bin_location_requests, public.truck_incidents
  from anon;
