-- WasteTrack: ข้อมูลสำหรับหน้าประชาชน (P1 · ดูรถและจุดเก็บตามวันเก็บ)
-- รันหลัง 01–02 · รันซ้ำได้
--
-- จุดเก็บถูกเก็บพิกัดตามเส้นทางรายวัน (Day1–Day5) ไม่ได้ระบุหมู่ทุกจุด
-- ประชาชนจึงเลือก "วันเก็บ" แล้วดูรถและจุดของเส้นทางวันนั้น

-- รายการวันเก็บ (ไม่รวมเส้นทางทดลอง)
create or replace function public.citizen_routes()
returns json
language sql
stable
security invoker
as $$
  select coalesce(json_agg(json_build_object(
           'code', r.code, 'name', r.name, 'villages', r.villages,
           'total', (select count(*) from public.bins b where b.route_id = r.id and b.active)
         ) order by r.code), '[]'::json)
  from public.routes r
  where r.code <> 'TEST'
$$;

-- สถานะวันนี้ของเส้นทางหนึ่ง (อ่านอย่างเดียว)
create or replace function public.citizen_route_status(p_route text)
returns json
language sql
stable
security invoker
as $$
  with route as (
    select * from public.routes where code = p_route
  ),
  rbins as (
    select b.* from public.bins b
    where b.active and b.route_id = (select id from route)
  ),
  today_round as (
    select cr.* from public.collection_rounds cr
    where cr.route_id = (select id from route)
      and (cr.started_at at time zone 'Asia/Bangkok')::date = (now() at time zone 'Asia/Bangkok')::date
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
    'code', p_route,
    'name', (select name from route),
    'villages', (select villages from route),
    'round_started_at', (select started_at from today_round),
    'round_ended_at', (select ended_at from today_round),
    'total', (select count(*) from rbins),
    'collected', (select count(*) from st join rbins v on v.id = st.bin_id where st.status = 'collected'),
    'updated_at', greatest((select max(created_at) from st), (select recorded_at from truck)),
    'truck', (select json_build_object('lat', lat, 'lng', lng, 'recorded_at', recorded_at) from truck),
    'bins', coalesce((
      select json_agg(json_build_object(
        'id', v.id, 'code', v.code, 'seq', v.seq, 'lat', v.lat, 'lng', v.lng,
        'note', v.note, 'status', coalesce(st.status, 'pending'), 'status_at', st.created_at
      ) order by v.seq)
      from rbins v left join st on st.bin_id = v.id
    ), '[]'::json)
  )
$$;

grant execute on function public.citizen_routes() to anon, authenticated;
grant execute on function public.citizen_route_status(text) to anon, authenticated;
