-- WasteTrack: ข้อมูลสำหรับหน้าประชาชน (P1 · ดูรถและจุดเก็บในหมู่บ้าน)
-- รันหลัง 01–02 · รันซ้ำได้

-- 1) เติมหมู่บ้านให้จุดที่ยังว่าง
--    ตอนลงพื้นที่จดหมู่ไว้เฉพาะจุดแรกของแต่ละหมู่ (เช่น "ป้ายหมู่13")
--    จุดถัดไปตามลำดับจึงอยู่หมู่เดียวกันจนกว่าจะเจอหมู่ใหม่
--    จุดก่อนป้ายแรกของเส้นทางใช้หมู่แรกในรายชื่อของเส้นทาง
with filled as (
  select b.id,
         coalesce(
           (select b2.village_moo from public.bins b2
             where b2.route_id = b.route_id and b2.seq <= b.seq and b2.village_moo is not null
             order by b2.seq desc limit 1),
           nullif(trim(split_part(r.villages, ',', 1)), '')
         ) as moo
  from public.bins b
  join public.routes r on r.id = b.route_id
  where b.village_moo is null and r.code <> 'TEST'
)
update public.bins b set village_moo = f.moo
from filled f
where b.id = f.id and f.moo is not null;

-- 2) รายชื่อหมู่บ้าน (ชื่อบ้านเติมภายหลังได้)
create table if not exists public.villages (
  moo   text primary key,           -- '1', '6', '13'
  name  text,                       -- 'บ้านแม่คะ'
  sort  int not null default 0
);
insert into public.villages (moo, sort)
select m::text, m from generate_series(1, 15) m
on conflict (moo) do nothing;

alter table public.villages enable row level security;
drop policy if exists villages_read on public.villages;
create policy villages_read on public.villages for select to anon, authenticated using (true);
grant select on public.villages to anon, authenticated;

-- จุดนี้อยู่ในหมู่นี้ไหม (รองรับค่าแบบ '7+11' ที่รถเก็บสลับสองหมู่)
create or replace function public.bin_in_moo(v text, moo text)
returns boolean language sql immutable as $$
  select v = moo or moo = any (string_to_array(v, '+'))
$$;

-- 3) สถานะวันนี้ของหมู่บ้านหนึ่ง สำหรับหน้าประชาชน (อ่านอย่างเดียว)
create or replace function public.citizen_village_status(p_moo text)
returns json
language sql
stable
security invoker
as $$
  with vbins as (
    select b.* from public.bins b
    join public.routes r on r.id = b.route_id
    where b.active and r.code <> 'TEST' and public.bin_in_moo(b.village_moo, p_moo)
  ),
  today_round as (
    select cr.* from public.collection_rounds cr
    where (cr.started_at at time zone 'Asia/Bangkok')::date = (now() at time zone 'Asia/Bangkok')::date
      and cr.route_id in (select route_id from vbins)
    order by cr.started_at desc
    limit 1
  ),
  st as (
    select s.bin_id, s.status, s.created_at
    from public.round_bin_status s
    where s.round_id = (select id from today_round)
  ),
  truck as (
    select t.lat, t.lng, t.recorded_at from public.truck_locations t
    where t.round_id = (select id from today_round)
    order by t.recorded_at desc limit 1
  )
  select json_build_object(
    'moo', p_moo,
    'name', (select name from public.villages where moo = p_moo),
    'round_started_at', (select started_at from today_round),
    'round_ended_at', (select ended_at from today_round),
    'total', (select count(*) from vbins),
    'collected', (select count(*) from st join vbins v on v.id = st.bin_id where st.status = 'collected'),
    'updated_at', greatest((select max(created_at) from st), (select recorded_at from truck)),
    'truck', (select json_build_object('lat', lat, 'lng', lng, 'recorded_at', recorded_at) from truck),
    'bins', coalesce((
      select json_agg(json_build_object(
        'id', v.id, 'code', v.code, 'seq', v.seq, 'lat', v.lat, 'lng', v.lng,
        'note', v.note, 'status', coalesce(st.status, 'pending'), 'status_at', st.created_at
      ) order by v.seq)
      from vbins v left join st on st.bin_id = v.id
    ), '[]'::json)
  )
$$;

grant execute on function public.citizen_village_status(text) to anon, authenticated;
grant execute on function public.bin_in_moo(text, text) to anon, authenticated;
