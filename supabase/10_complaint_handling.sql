-- WasteTrack: หัวหน้าฝ่ายจัดการเรื่องแจ้งปัญหาขยะ (S16 รายการ · S17 มอบหมายงานแก้ไข)
-- รันหลัง 09 · รันซ้ำได้
--
-- สถานะเรื่อง: new (ใหม่) → assigned (มอบหมายแล้ว) → resolved (แก้ไขแล้ว)
-- ยังไม่มีตารางรถ จึงมอบหมายให้ "เส้นทาง" (รถที่วิ่งเส้นทางนั้น)

alter table public.complaints
  add column if not exists assigned_route  text,
  add column if not exists assign_note     text,
  add column if not exists assigned_at     timestamptz,
  add column if not exists assigned_by     uuid references auth.users (id),
  add column if not exists resolved_at     timestamptz,
  add column if not exists resolved_by     uuid references auth.users (id),
  add column if not exists resolution_note text;

-- หัวหน้าฝ่ายอ่านเรื่องทั้งหมดได้ (ประชาชนยังอ่านไม่ได้ เพราะมีเลขบัตรและเบอร์โทร)
grant select on public.complaints to authenticated;
drop policy if exists complaints_supervisor_read on public.complaints;
create policy complaints_supervisor_read on public.complaints
  for select to authenticated using (public.is_supervisor());

-- หัวหน้าฝ่ายดูรูปที่แนบได้ (แอปขอลิงก์ชั่วคราวแบบ signed URL)
drop policy if exists complaint_photos_supervisor_read on storage.objects;
create policy complaint_photos_supervisor_read on storage.objects
  for select to authenticated
  using (bucket_id = 'complaint-photos' and public.is_supervisor());

-- มอบหมายงาน (แก้การมอบหมายซ้ำได้ ถ้ายังไม่ปิดเรื่อง)
create or replace function public.assign_complaint(p_id uuid, p_route text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  if not exists (select 1 from public.routes where code = p_route) then
    raise exception 'ไม่พบเส้นทาง %', p_route;
  end if;
  update public.complaints
     set status = 'assigned', assigned_route = p_route, assign_note = nullif(trim(p_note), ''),
         assigned_at = now(), assigned_by = auth.uid()
   where id = p_id and status <> 'resolved';
  if not found then raise exception 'ไม่พบเรื่อง หรือเรื่องนี้ปิดแล้ว'; end if;
end;
$$;

-- ปิดเรื่อง (แก้ไขแล้ว)
create or replace function public.resolve_complaint(p_id uuid, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  update public.complaints
     set status = 'resolved', resolution_note = nullif(trim(p_note), ''),
         resolved_at = now(), resolved_by = auth.uid()
   where id = p_id and status <> 'resolved';
  if not found then raise exception 'ไม่พบเรื่อง หรือเรื่องนี้ปิดแล้ว'; end if;
end;
$$;

revoke all on function public.assign_complaint(uuid, text, text) from public;
revoke all on function public.resolve_complaint(uuid, text) from public;
grant execute on function public.assign_complaint(uuid, text, text) to authenticated;
grant execute on function public.resolve_complaint(uuid, text) to authenticated;
