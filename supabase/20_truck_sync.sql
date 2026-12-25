-- M4/M5/M6/M10 · มือถือประจำรถส่งข้อมูลรอบเก็บ
-- แอปบันทึกลงเครื่องก่อน (ใช้ได้ตอนไม่มีสัญญาณ) แล้วส่งเป็นชุดเมื่อมีสัญญาณ
-- ทุกรายการมี id ที่แอปสร้างเอง ส่งซ้ำได้ไม่เกิดข้อมูลซ้ำ

alter table public.collection_rounds
  add column if not exists trial boolean not null default false;   -- เส้นทางทดลอง ไม่นับในรายงาน

-- p_ops: [{op:'start'|'event'|'pos'|'end', ...}] ตามลำดับที่เกิด
create or replace function public.truck_sync(p_device_id text, p_ops jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  v    public.vehicles;
  o    jsonb;
  n    int := 0;
  rid  uuid;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then
    raise exception 'เครื่องนี้ยังไม่ได้ผูกกับรถ หรือหัวหน้างานยกเลิกแล้ว' using errcode = '42501';
  end if;

  for o in select * from jsonb_array_elements(coalesce(p_ops, '[]'::jsonb)) loop
    case o->>'op'
      when 'start' then
        insert into public.collection_rounds
          (id, route_id, device_id, vehicle_id, started_at, work_date, makeup_for, makeup_reason, trial)
        select (o->>'id')::uuid, r.id, p_device_id, v.id,
               coalesce((o->>'at')::timestamptz, now()),
               (o->>'work_date')::date, (o->>'makeup_for')::date, nullif(o->>'makeup_reason', ''),
               coalesce((o->>'trial')::boolean, false)
          from public.routes r where r.code = o->>'route'
        on conflict (id) do nothing;
      when 'event' then
        rid := (o->>'round_id')::uuid;
        if exists (select 1 from public.collection_rounds where id = rid and vehicle_id = v.id) then
          insert into public.collection_events (id, round_id, bin_id, status, reason, lat, lng, accuracy_m, created_at)
          values ((o->>'id')::uuid, rid, (o->>'bin_id')::uuid, o->>'status', nullif(o->>'reason', ''),
                  (o->>'lat')::double precision, (o->>'lng')::double precision, (o->>'accuracy_m')::real,
                  coalesce((o->>'at')::timestamptz, now()))
          on conflict (id) do nothing;
        end if;
      when 'pos' then
        rid := (o->>'round_id')::uuid;
        if exists (select 1 from public.collection_rounds where id = rid and vehicle_id = v.id) then
          insert into public.truck_locations (round_id, lat, lng, accuracy_m, speed_mps, recorded_at)
          values (rid, (o->>'lat')::double precision, (o->>'lng')::double precision,
                  (o->>'accuracy_m')::real, (o->>'speed_mps')::real, coalesce((o->>'at')::timestamptz, now()));
        end if;
      when 'end' then
        update public.collection_rounds
           set ended_at = coalesce((o->>'at')::timestamptz, now())
         where id = (o->>'round_id')::uuid and vehicle_id = v.id and ended_at is null;
      else
        null;
    end case;
    n := n + 1;
  end loop;
  return json_build_object('ok', n);
end;
$$;

-- เปิดแอปใหม่ / ติดตั้งใหม่: รอบล่าสุดของเส้นทางนี้ในวันทำงานนี้ (ถ้ามี) พร้อมสถานะทุกจุด
create or replace function public.truck_round_state(p_device_id text, p_route text, p_work_date date,
                                                    p_makeup_for date default null)
returns json language plpgsql security definer set search_path = public as $$
declare
  v  public.vehicles;
  cr public.collection_rounds;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then
    raise exception 'เครื่องนี้ยังไม่ได้ผูกกับรถ หรือหัวหน้างานยกเลิกแล้ว' using errcode = '42501';
  end if;
  select c.* into cr
    from public.collection_rounds c join public.routes r on r.id = c.route_id
   where c.vehicle_id = v.id and r.code = p_route and c.work_date = p_work_date
     and c.makeup_for is not distinct from p_makeup_for
   order by c.started_at desc limit 1;
  if cr.id is null then return null; end if;
  return json_build_object(
    'id', cr.id, 'started_at', cr.started_at, 'ended_at', cr.ended_at,
    'statuses', (select coalesce(json_agg(json_build_object(
                   'bin_id', s.bin_id, 'status', s.status, 'reason', s.reason, 'at', s.created_at)), '[]'::json)
                 from public.round_bin_status s where s.round_id = cr.id));
end;
$$;

revoke all on function public.truck_sync(text, jsonb) from public;
grant execute on function public.truck_sync(text, jsonb) to anon, authenticated;
revoke all on function public.truck_round_state(text, text, date, date) from public;
grant execute on function public.truck_round_state(text, text, date, date) to anon, authenticated;
