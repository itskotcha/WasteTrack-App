-- M7 แจ้งตำแหน่งจริง · M9 แจ้งเหตุขัดข้อง (ส่งผ่าน truck_sync เพื่อให้ใช้ได้ตอนไม่มีสัญญาณ)
-- รันหลัง 20 · รันซ้ำได้ · จากนั้นรัน 09 และ 13 ใหม่ (ไม่นับรอบทดลอง + แสดงเหตุขัดข้องในภาพรวม)

create table if not exists public.truck_incidents (
  id               uuid primary key,
  vehicle_id       uuid references public.vehicles(id) on delete set null,
  round_id         uuid references public.collection_rounds(id) on delete set null,
  kind             text not null,          -- รถเสีย / ถนนปิด / น้ำท่วม / รถเต็ม ต้องไปทิ้ง / อื่น ๆ
  note             text,
  near_bin         text,                   -- รหัสจุดที่อยู่ใกล้ตอนแจ้ง
  lat              double precision,
  lng              double precision,
  pause            boolean not null default false,   -- พักรอบชั่วคราว (ช่วงพักไม่นับเป็นเวลาเก็บ)
  resumed_at       timestamptz,
  created_at       timestamptz not null default now(),
  acknowledged_at  timestamptz,
  acknowledged_by  uuid references auth.users(id)
);
alter table public.truck_incidents enable row level security;   -- อ่าน/เขียนผ่านฟังก์ชันเท่านั้น

-- เพิ่ม op 'location' (M7) 'incident' / 'resume' (M9) ใน truck_sync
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
    rid := nullif(o->>'round_id', '')::uuid;
    if rid is not null and not exists (select 1 from public.collection_rounds where id = rid and vehicle_id = v.id)
       and o->>'op' <> 'start' then
      rid := null;
    end if;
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
        if rid is not null then
          insert into public.collection_events (id, round_id, bin_id, status, reason, lat, lng, accuracy_m, created_at)
          values ((o->>'id')::uuid, rid, (o->>'bin_id')::uuid, o->>'status', nullif(o->>'reason', ''),
                  (o->>'lat')::double precision, (o->>'lng')::double precision, (o->>'accuracy_m')::real,
                  coalesce((o->>'at')::timestamptz, now()))
          on conflict (id) do nothing;
        end if;
      when 'pos' then
        if rid is not null then
          insert into public.truck_locations (round_id, lat, lng, accuracy_m, speed_mps, recorded_at)
          values (rid, (o->>'lat')::double precision, (o->>'lng')::double precision,
                  (o->>'accuracy_m')::real, (o->>'speed_mps')::real, coalesce((o->>'at')::timestamptz, now()));
        end if;
      when 'end' then
        update public.collection_rounds
           set ended_at = coalesce((o->>'at')::timestamptz, now())
         where id = rid and ended_at is null;
      when 'location' then
        -- หมุดยังไม่ย้ายจนกว่าหัวหน้างานจะอนุมัติ (S4/S5)
        insert into public.bin_location_requests
          (id, bin_id, round_id, device_id, lat, lng, accuracy_m, old_lat, old_lng, created_at)
        select (o->>'id')::uuid, b.id, rid, p_device_id,
               (o->>'lat')::double precision, (o->>'lng')::double precision, (o->>'accuracy_m')::double precision,
               b.lat, b.lng, coalesce((o->>'at')::timestamptz, now())
          from public.bins b where b.id = (o->>'bin_id')::uuid
        on conflict (id) do nothing;
      when 'incident' then
        insert into public.truck_incidents (id, vehicle_id, round_id, kind, note, near_bin, lat, lng, pause, created_at)
        values ((o->>'id')::uuid, v.id, rid, o->>'kind', nullif(o->>'note', ''), nullif(o->>'near_bin', ''),
                (o->>'lat')::double precision, (o->>'lng')::double precision,
                coalesce((o->>'pause')::boolean, false), coalesce((o->>'at')::timestamptz, now()))
        on conflict (id) do nothing;
      when 'resume' then
        update public.truck_incidents
           set resumed_at = coalesce((o->>'at')::timestamptz, now())
         where id = (o->>'incident_id')::uuid and vehicle_id = v.id and resumed_at is null;
      else
        null;
    end case;
    n := n + 1;
  end loop;
  return json_build_object('ok', n);
end;
$$;

-- หัวหน้างานกดรับทราบเหตุขัดข้อง
create or replace function public.acknowledge_incident(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  update public.truck_incidents set acknowledged_at = now(), acknowledged_by = auth.uid()
   where id = p_id and acknowledged_at is null;
end;
$$;

revoke all on function public.truck_sync(text, jsonb) from public;
grant execute on function public.truck_sync(text, jsonb) to anon, authenticated;
revoke all on function public.acknowledge_incident(uuid) from public;
grant execute on function public.acknowledge_incident(uuid) to authenticated;
