-- M1 · ผูกเครื่องกับรถ: กรอกทะเบียน + รหัส 8 ตัว (แทนการสแกน QR) และตรวจว่าเครื่องยังผูกอยู่

-- กรอกรหัสด้วยมือ: ต้องตรงทั้งทะเบียนและรหัสที่หัวหน้างานสร้างใน S11
create or replace function public.pair_device_code(p_plate text, p_code text, p_device_id text,
                                                   p_model text default null, p_os text default null,
                                                   p_app text default null)
returns json language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  select exists(
    select 1 from public.vehicles
     where pair_token = upper(trim(p_code)) and pair_expires > now() and active
       and replace(lower(plate), ' ', '') = replace(lower(trim(p_plate)), ' ', '')
  ) into ok;
  if not ok then raise exception 'ทะเบียนหรือรหัสไม่ถูกต้อง หรือรหัสหมดอายุ ขอรหัสใหม่จากหัวหน้างาน'; end if;
  return public.pair_device(p_code, p_device_id, p_model, p_os, p_app);
end;
$$;

-- เปิดแอปทุกครั้ง: เครื่องนี้ยังผูกกับรถคันไหน (null = ถูกยกเลิกแล้ว) และอัปเดตเวอร์ชันแอป
create or replace function public.truck_session(p_device_id text, p_app text default null)
returns json language plpgsql security definer set search_path = public as $$
declare v public.vehicles;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then return null; end if;
  update public.vehicles set app_version = coalesce(p_app, app_version) where id = v.id;
  return json_build_object('vehicle_id', v.id, 'plate', v.plate);
end;
$$;

revoke all on function public.pair_device_code(text, text, text, text, text, text) from public;
grant execute on function public.pair_device_code(text, text, text, text, text, text) to anon, authenticated;
revoke all on function public.truck_session(text, text) from public;
grant execute on function public.truck_session(text, text) to anon, authenticated;
