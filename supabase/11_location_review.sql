-- WasteTrack: หัวหน้าฝ่ายตรวจคำขอแก้ตำแหน่งหมุด (S4 รายการ · S5 ตรวจคำขอ)
-- รันหลัง 10 · รันซ้ำได้
--
-- ฟังก์ชันเดิม approve/reject/revert_location_request ยังเปิดให้แอปต้นแบบ (PIN) ใช้อยู่
-- แอปใหม่ใช้ review_location_request ซึ่งตรวจสิทธิ์หัวหน้าฝ่ายและบันทึกว่าใครตัดสิน

alter table public.bin_location_requests
  add column if not exists decided_by   uuid references auth.users (id),
  add column if not exists approved_lat double precision,   -- ตำแหน่งที่ใช้จริง (ถ้าหัวหน้าฝ่ายปรับเอง)
  add column if not exists approved_lng double precision;

-- ประวัติการแก้จุดถังขยะ (ใช้ในหน้า S15 ประวัติจุด และย้อนกลับได้)
create table if not exists public.bin_edits (
  id          bigint generated always as identity primary key,
  bin_id      uuid not null references public.bins (id) on delete cascade,
  action      text not null,          -- move | add | delete | edit
  source      text not null,          -- location_request | supervisor | admin
  request_id  uuid references public.bin_location_requests (id),
  old_lat double precision, old_lng double precision,
  new_lat double precision, new_lng double precision,
  old_data jsonb, new_data jsonb,     -- ช่องอื่นที่แก้ (หมู่ หมายเหตุ ฯลฯ)
  edited_by   uuid references auth.users (id),
  created_at  timestamptz not null default now()
);
create index if not exists bin_edits_bin_idx on public.bin_edits (bin_id, created_at desc);
alter table public.bin_edits enable row level security;
revoke all on public.bin_edits from anon;
grant select on public.bin_edits to authenticated;
drop policy if exists bin_edits_supervisor_read on public.bin_edits;
create policy bin_edits_supervisor_read on public.bin_edits
  for select to authenticated using (public.is_supervisor());

-- เพิ่มช่องท้ายมุมมองเดิม (แอปต้นแบบยังอ่านได้เหมือนเดิม)
create or replace view public.location_request_view as
select q.id, q.bin_id, q.round_id, q.device_id, q.lat, q.lng, q.accuracy_m,
       q.old_lat, q.old_lng, q.status, q.created_at, q.decided_at,
       b.code as bin_code, b.seq as bin_seq, b.lat as cur_lat, b.lng as cur_lng,
       rt.code as route_code, rt.name as route_name,
       coalesce(b.village_moo, b.village_moo_guess) as village_moo,
       q.approved_lat, q.approved_lng
from public.bin_location_requests q
join public.bins b on b.id = q.bin_id
join public.routes rt on rt.id = b.route_id;

-- p_action: approve | reject · ส่ง p_lat/p_lng มาเมื่อหัวหน้าฝ่ายลากหมุดปรับเอง
create or replace function public.review_location_request(
  p_id uuid, p_action text, p_lat double precision default null, p_lng double precision default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.bin_location_requests;
  b public.bins;
  nlat double precision;
  nlng double precision;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  select * into r from public.bin_location_requests where id = p_id for update;
  if r.id is null or r.status <> 'pending' then
    raise exception 'คำขอนี้ถูกตัดสินไปแล้ว';
  end if;

  if p_action = 'reject' then
    update public.bin_location_requests
       set status = 'rejected', decided_at = now(), decided_by = auth.uid()
     where id = p_id;
    return;
  elsif p_action <> 'approve' then
    raise exception 'p_action ต้องเป็น approve หรือ reject';
  end if;

  select * into b from public.bins where id = r.bin_id for update;
  nlat := coalesce(p_lat, r.lat);
  nlng := coalesce(p_lng, r.lng);

  update public.bin_location_requests
     set status = 'approved', decided_at = now(), decided_by = auth.uid(),
         old_lat = b.lat, old_lng = b.lng, approved_lat = nlat, approved_lng = nlng
   where id = p_id;
  update public.bins set lat = nlat, lng = nlng where id = b.id;
  insert into public.bin_edits (bin_id, action, source, request_id, old_lat, old_lng, new_lat, new_lng, edited_by)
  values (b.id, 'move', 'location_request', p_id, b.lat, b.lng, nlat, nlng, auth.uid());

  -- คำขออื่นของจุดเดียวกันที่ยังค้างถือว่าตกไป
  update public.bin_location_requests
     set status = 'rejected', decided_at = now(), decided_by = auth.uid()
   where bin_id = b.id and status = 'pending' and id <> p_id;
end;
$$;

revoke all on function public.review_location_request(uuid, text, double precision, double precision) from public;
grant execute on function public.review_location_request(uuid, text, double precision, double precision) to authenticated;
