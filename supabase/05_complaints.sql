-- WasteTrack: แจ้งปัญหาขยะ (P2–P4 ประชาชน, C1 เคาน์เตอร์)
-- รันหลัง 04 · รันซ้ำได้

create table if not exists public.complaints (
  id           uuid primary key default gen_random_uuid(),
  case_no      bigint generated always as identity unique,   -- เลขที่เรื่อง แสดงเป็น #0128
  type         text not null check (type in ('litter', 'broken_bin', 'roadside', 'other')),
  detail       text,
  route_code   text,                                         -- วันเก็บที่ผู้แจ้งดูอยู่ (Day1–Day5)
  place        text,                                         -- 'วันที่ 2 · ใกล้จุด MK-02-003'
  lat          double precision,
  lng          double precision,
  phone        text,
  reporter     text,                                         -- ชื่อผู้แจ้ง (กรอกที่เคาน์เตอร์)
  channel      text not null default 'citizen_app' check (channel in ('citizen_app', 'counter')),
  photos       text[] not null default '{}',                 -- path ใน bucket complaint-photos
  status       text not null default 'new' check (status in ('new', 'assigned', 'resolved')),
  created_at   timestamptz not null default now()
);
create index if not exists complaints_created_idx on public.complaints (created_at desc);

-- ประชาชนไม่ต้องล็อกอิน: ส่งเรื่องผ่านฟังก์ชันนี้เท่านั้น
-- (ไม่เปิดให้อ่านรายการของคนอื่น เพราะมีเลขบัตรประชาชนและเบอร์โทร)
alter table public.complaints enable row level security;
revoke all on public.complaints from anon;

alter table public.complaints
  add column if not exists citizen_id    text,     -- เลขบัตรประจำตัวประชาชน
  add column if not exists line_id       text,
  add column if not exists email         text,
  add column if not exists address       text,     -- ที่อยู่ผู้แจ้ง
  add column if not exists village_name  text,     -- หมู่บ้าน
  add column if not exists village_no    text,     -- หมู่ที่
  add column if not exists site_address  text,     -- ที่อยู่ของสถานที่ใช้บริการจัดเก็บขยะ หรือจุดสังเกต
  add column if not exists wants_service boolean not null default false;  -- ขอใช้บริการจัดเก็บขยะ (ชำระค่าธรรมเนียม)

-- ส่งเรื่องเป็น JSON ก้อนเดียว เพิ่มช่องในฟอร์มได้โดยไม่ต้องเปลี่ยนรูปแบบฟังก์ชัน
create or replace function public.submit_report(p jsonb)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.complaints;
  t text := nullif(trim(p->>'reporter'), '');
  cid text := regexp_replace(coalesce(p->>'citizen_id', ''), '\D', '', 'g');
  ph text := nullif(trim(p->>'phone'), '');
begin
  if t is null then raise exception 'กรอกชื่อ-นามสกุล'; end if;
  if length(cid) <> 13 then raise exception 'เลขบัตรประจำตัวประชาชนต้องมี 13 หลัก'; end if;
  if ph is null then raise exception 'กรอกเบอร์โทรศัพท์'; end if;
  if jsonb_array_length(coalesce(p->'photos', '[]'::jsonb)) > 3 then raise exception 'แนบรูปได้ไม่เกิน 3 รูป'; end if;

  insert into public.complaints (
    type, detail, route_code, place, lat, lng, photos, channel,
    reporter, citizen_id, phone, line_id, email, address,
    village_name, village_no, site_address, wants_service
  ) values (
    p->>'type', nullif(trim(p->>'detail'), ''), p->>'route', p->>'place',
    (p->>'lat')::double precision, (p->>'lng')::double precision,
    coalesce(array(select jsonb_array_elements_text(p->'photos')), '{}'),
    coalesce(p->>'channel', 'citizen_app'),
    t, cid, ph,
    nullif(trim(p->>'line_id'), ''), nullif(trim(p->>'email'), ''), nullif(trim(p->>'address'), ''),
    nullif(trim(p->>'village_name'), ''), nullif(trim(p->>'village_no'), ''),
    nullif(trim(p->>'site_address'), ''), coalesce((p->>'wants_service')::boolean, false)
  )
  returning * into r;
  return json_build_object('id', r.id, 'case_no', r.case_no, 'created_at', r.created_at);
end;
$$;

revoke all on function public.submit_report(jsonb) from public;
grant execute on function public.submit_report(jsonb) to anon, authenticated;

-- ที่เก็บรูปแนบ: อัปโหลดได้อย่างเดียว (ไม่เปิดให้ดูรายการไฟล์)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('complaint-photos', 'complaint-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists complaint_photos_upload on storage.objects;
create policy complaint_photos_upload on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'complaint-photos');
