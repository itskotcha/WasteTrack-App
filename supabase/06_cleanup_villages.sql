-- WasteTrack: ล้างของเก่าจากช่วงที่หน้าประชาชนเลือกตามหมู่บ้าน
-- (ตอนนี้เลือกตามวันเก็บ ดู 04) · รันครั้งเดียวกับฐานข้อมูลที่เคยรัน 04 รุ่นแรก · รันซ้ำได้

-- เหลือเฉพาะหมู่ที่จดไว้จริงในหมายเหตุตอนลงพื้นที่ (เช่น "หมู่6", "ป้ายหมู่13")
update public.bins set village_moo = substring(note from 'หมู่ ?([0-9]+)')
where route_id in (select id from public.routes where code <> 'TEST');

drop function if exists public.citizen_village_status(text);
drop function if exists public.bin_in_moo(text, text);
drop function if exists public.submit_complaint(text, text, text, text, double precision, double precision, text, text[], text, text);
drop function if exists public.submit_complaint(text, text, text, text, double precision, double precision, text, text[], text, text, boolean);
alter table public.complaints drop column if exists moo;
drop table if exists public.villages;
