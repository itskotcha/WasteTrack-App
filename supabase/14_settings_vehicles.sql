-- WasteTrack: แท็บเพิ่มเติมของหัวหน้าฝ่าย
-- S11 รถและอุปกรณ์ (ผูกมือถือกับรถด้วย QR) · S12 ตั้งค่าการแจ้งเตือน · ประวัติการแก้ไขทั้งหมด
-- รันหลัง 13 · รันซ้ำได้

-- ---------- S12 ค่าที่มือถือประจำรถทุกเครื่องใช้ ----------
create table if not exists public.app_settings (
  id          int primary key default 1 check (id = 1),
  data        jsonb not null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid references auth.users (id)
);
insert into public.app_settings (id, data) values (1, jsonb_build_object(
  'alert_radius_m', 20,          -- เข้าใกล้จุดกี่เมตรจึงแจ้งเตือน
  'lookahead_points', 3,         -- จุดที่มองล่วงหน้า
  'group_radius_m', 8,           -- จุดใกล้กันไม่เกินกี่เมตรยืนยันเป็นกลุ่มได้ (0 = ปิด)
  'gps_accept_m', 30,            -- ความแม่น GPS ที่ยอมรับ
  'request_min_accuracy_m', 10,  -- ความแม่นขั้นต่ำตอนแจ้งแก้ตำแหน่ง
  'fail_reasons', jsonb_build_array('ไม่มีขยะ', 'เข้าไม่ถึง / รถเข้าไม่ได้', 'ถังเสียหาย', 'อื่น ๆ')
)) on conflict (id) do nothing;
alter table public.app_settings enable row level security;
grant select on public.app_settings to anon, authenticated;
drop policy if exists app_settings_read on public.app_settings;
create policy app_settings_read on public.app_settings for select to anon, authenticated using (true);

create or replace function public.save_app_settings(p jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  update public.app_settings set data = data || p, updated_at = now(), updated_by = auth.uid() where id = 1;
end;
$$;

-- ---------- S11 รถ 1 คัน = มือถือ 1 เครื่อง ----------
create table if not exists public.vehicles (
  id            uuid primary key default gen_random_uuid(),
  plate         text not null unique,       -- ทะเบียน เช่น 82-1234
  note          text,
  device_id     text unique,                -- id ที่แอปบนมือถือประจำรถสร้างไว้
  device_model  text,
  os_version    text,
  app_version   text,
  paired_at     timestamptz,
  pair_token    text unique,
  pair_expires  timestamptz,
  active        boolean not null default true,
  created_at    timestamptz not null default now()
);
alter table public.vehicles enable row level security;
revoke all on public.vehicles from anon;

-- รายการรถ + เห็นล่าสุดเมื่อไร (จากตำแหน่งรถของเครื่องที่ผูกไว้)
create or replace function public.supervisor_vehicles()
returns json language sql stable security definer set search_path = public as $$
  select case when not public.is_supervisor() then null else coalesce(json_agg(json_build_object(
      'id', v.id, 'plate', v.plate, 'note', v.note, 'device_id', v.device_id,
      'device_model', v.device_model, 'os_version', v.os_version, 'app_version', v.app_version,
      'paired_at', v.paired_at,
      'pair_token', case when v.pair_expires > now() then v.pair_token end,
      'pair_expires', case when v.pair_expires > now() then v.pair_expires end,
      'last_seen', (select max(t.recorded_at) from public.truck_locations t
                    join public.collection_rounds r on r.id = t.round_id
                    where v.device_id is not null and r.device_id = v.device_id)
    ) order by v.plate), '[]'::json) end
  from public.vehicles v where v.active
$$;

create or replace function public.save_vehicle(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare vid uuid;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  if nullif(trim(p->>'plate'), '') is null then raise exception 'กรอกทะเบียนรถ'; end if;
  if p->>'id' is null then
    insert into public.vehicles (plate, note) values (trim(p->>'plate'), nullif(trim(p->>'note'), ''))
    returning id into vid;
  else
    update public.vehicles set plate = trim(p->>'plate'), note = nullif(trim(p->>'note'), ''),
      active = coalesce((p->>'active')::boolean, active)
    where id = (p->>'id')::uuid returning id into vid;
  end if;
  return vid;
exception when unique_violation then
  raise exception 'ทะเบียน % มีอยู่แล้ว', trim(p->>'plate');
end;
$$;

-- สร้างรหัสผูกเครื่อง (ใส่ใน QR) อายุ 10 นาที
create or replace function public.new_pair_token(p_vehicle uuid)
returns json language plpgsql security definer set search_path = public as $$
declare tok text; exp timestamptz := now() + interval '10 minutes';
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  tok := upper(substr(md5(gen_random_uuid()::text), 1, 8));
  update public.vehicles set pair_token = tok, pair_expires = exp where id = p_vehicle;
  return json_build_object('token', tok, 'expires', exp);
end;
$$;

-- ยกเลิกเครื่องเดิม (ต้องผูกใหม่ด้วย QR)
create or replace function public.unpair_vehicle(p_vehicle uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  update public.vehicles set device_id = null, device_model = null, os_version = null,
    app_version = null, paired_at = null where id = p_vehicle;
end;
$$;

-- มือถือประจำรถสแกน QR (หน้า M1) ไม่ต้องล็อกอิน: รหัสถูกและยังไม่หมดอายุจึงผูกได้
create or replace function public.pair_device(p_token text, p_device_id text, p_model text default null,
                                              p_os text default null, p_app text default null)
returns json language plpgsql security definer set search_path = public as $$
declare v public.vehicles;
begin
  select * into v from public.vehicles
   where pair_token = upper(trim(p_token)) and pair_expires > now() and active for update;
  if v.id is null then raise exception 'QR ไม่ถูกต้องหรือหมดอายุ ขอ QR ใหม่จากหัวหน้างาน'; end if;
  update public.vehicles set device_id = null where device_id = p_device_id and id <> v.id;
  update public.vehicles set device_id = p_device_id, device_model = p_model, os_version = p_os,
    app_version = p_app, paired_at = now(), pair_token = null, pair_expires = null
  where id = v.id;
  return json_build_object('vehicle_id', v.id, 'plate', v.plate);
end;
$$;

-- ---------- ประวัติการแก้ไขทั้งหมด (ล่าสุดก่อน) ----------
create or replace function public.recent_bin_edits(p_limit int default 100)
returns json language sql stable security definer set search_path = public as $$
  select case when not public.is_supervisor() then null else coalesce(json_agg(x), '[]'::json) end
  from (
    select e.action, e.source, e.reason, e.created_at, e.old_data, e.new_data,
           e.old_lat, e.old_lng, e.new_lat, e.new_lng,
           b.code as bin_code, r.code as route_code,
           coalesce(s.display_name, case when e.source = 'location_request' then 'อนุมัติคำขอจากรถ' end) as by
    from public.bin_edits e
    join public.bins b on b.id = e.bin_id
    join public.routes r on r.id = b.route_id
    left join public.staff_profiles s on s.user_id = e.edited_by
    order by e.created_at desc, e.id desc
    limit greatest(1, least(p_limit, 500))
  ) x
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'save_app_settings(jsonb)', 'supervisor_vehicles()', 'save_vehicle(jsonb)',
    'new_pair_token(uuid)', 'unpair_vehicle(uuid)', 'recent_bin_edits(int)']
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  revoke all on function public.pair_device(text, text, text, text, text) from public;
  grant execute on function public.pair_device(text, text, text, text, text) to anon, authenticated;
end $$;
