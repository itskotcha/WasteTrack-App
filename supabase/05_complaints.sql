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

-- ประชาชนไม่ต้องล็อกอิน: ส่งเรื่องผ่านฟังก์ชันนี้เท่านั้น (ไม่เปิดให้อ่านรายการของคนอื่น)
alter table public.complaints enable row level security;
revoke all on public.complaints from anon;

create or replace function public.submit_complaint(
  p_type text,
  p_detail text,
  p_route text,
  p_place text,
  p_lat double precision,
  p_lng double precision,
  p_phone text,
  p_photos text[] default '{}',
  p_channel text default 'citizen_app',
  p_reporter text default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.complaints;
begin
  if coalesce(array_length(p_photos, 1), 0) > 3 then
    raise exception 'แนบรูปได้ไม่เกิน 3 รูป';
  end if;
  insert into public.complaints (type, detail, route_code, place, lat, lng, phone, photos, channel, reporter)
  values (p_type, nullif(trim(p_detail), ''), p_route, p_place, p_lat, p_lng,
          nullif(trim(p_phone), ''), coalesce(p_photos, '{}'), p_channel, nullif(trim(p_reporter), ''))
  returning * into r;
  return json_build_object('id', r.id, 'case_no', r.case_no, 'created_at', r.created_at);
end;
$$;

revoke all on function public.submit_complaint(text, text, text, text, double precision, double precision, text, text[], text, text) from public;
grant execute on function public.submit_complaint(text, text, text, text, double precision, double precision, text, text[], text, text) to anon, authenticated;

-- ที่เก็บรูปแนบ: อัปโหลดได้อย่างเดียว (ไม่เปิดให้ดูรายการไฟล์)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('complaint-photos', 'complaint-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists complaint_photos_upload on storage.objects;
create policy complaint_photos_upload on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'complaint-photos');
