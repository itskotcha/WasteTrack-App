-- WasteTrack: รายชื่อหมู่บ้าน + หมู่ที่คาดไว้ของแต่ละจุด (รอยืนยันตอนลงพื้นที่ทดสอบ)
-- รันหลัง 06 · รันซ้ำได้
--
-- bins.village_moo        = หมู่ที่ยืนยันแล้ว (จดตอนลงพื้นที่ หรือแก้โดยผู้ดูแล)
-- bins.village_moo_guess  = หมู่ที่คาดจากลำดับจุด ใช้เป็นค่าเสนอในฟอร์มแก้ไขจุดเท่านั้น

create table if not exists public.villages (
  moo   text primary key,     -- '1' ... '15'
  name  text,                 -- ชื่อบ้าน เติมภายหลัง
  sort  int not null default 0
);
insert into public.villages (moo, sort)
select m::text, m from generate_series(1, 15) m
on conflict (moo) do nothing;
alter table public.villages enable row level security;
drop policy if exists villages_read on public.villages;
create policy villages_read on public.villages for select to anon, authenticated using (true);
grant select on public.villages to anon, authenticated;

alter table public.bins add column if not exists village_moo_guess text;
comment on column public.bins.village_moo_guess is
  'หมู่ที่คาดจากลำดับจุด (ต่อจากป้ายหมู่ล่าสุดในเส้นทาง) ใช้เป็นค่าเสนอตอนแก้ไขจุด ยังไม่ใช่ข้อมูลจริง';
comment on column public.bins.village_moo is 'หมู่ที่ยืนยันแล้ว (จดตอนลงพื้นที่ หรือแก้โดยผู้ดูแล)';

-- จุดถัดจาก "ป้ายหมู่" ตามลำดับน่าจะอยู่หมู่เดียวกันจนกว่าจะเจอป้ายใหม่
-- จุดก่อนป้ายแรกของเส้นทางใช้หมู่แรกในรายชื่อของเส้นทาง
update public.bins b set village_moo_guess = coalesce(
  (select b2.village_moo from public.bins b2
    where b2.route_id = b.route_id and b2.seq <= b.seq and b2.village_moo is not null
    order by b2.seq desc limit 1),
  (select nullif(trim(split_part(r.villages, ',', 1)), '') from public.routes r where r.id = b.route_id)
)
where b.route_id in (select id from public.routes where code <> 'TEST');
