-- WasteTrack: โครงสร้างตารางสำหรับต้นแบบ
-- รันใน Supabase > SQL Editor ครั้งเดียว (รันซ้ำได้ ไม่ลบข้อมูลเดิม)

create extension if not exists pgcrypto;

-- เส้นทางเก็บขยะ 1 เส้นทาง = 1 วันที่ลงพื้นที่ (Day1..Day5) และเส้นทาง TEST สำหรับทดลอง
create table if not exists public.routes (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,          -- 'Day1', 'TEST'
  name        text not null,
  villages    text,                           -- หมู่บ้านที่ผ่าน เช่น '1, 13, 10'
  created_at  timestamptz not null default now()
);

-- จุดถังขยะ (และจุดที่วางขยะแต่ไม่มีถัง)
create table if not exists public.bins (
  id            uuid primary key default gen_random_uuid(),
  route_id      uuid not null references public.routes(id) on delete cascade,
  code          text not null,                -- 'MK-01-001', 'ไม่มีถัง 01'
  seq           int  not null,                -- ลำดับการเก็บจริง (หัวหน้าฝ่ายแก้ไขได้)
  lat           double precision not null,
  lng           double precision not null,
  has_bin       boolean not null default true,
  village_moo   text,
  note          text,                         -- คำอธิบายจาก My Maps
  field_time    text,                         -- เวลาที่บันทึกตอนลงพื้นที่ (ใช้เป็นเส้นฐาน K-05)
  active        boolean not null default true,
  created_at    timestamptz not null default now(),
  unique (route_id, code)
);
create index if not exists bins_route_seq_idx on public.bins (route_id, seq);

-- รอบการเก็บ 1 ครั้ง
create table if not exists public.collection_rounds (
  id          uuid primary key default gen_random_uuid(),
  route_id    uuid not null references public.routes(id) on delete cascade,
  device_id   text,
  started_at  timestamptz not null default now(),
  ended_at    timestamptz
);

-- การยืนยันของพนักงาน (สถานะล่าสุดของจุดในรอบ = เหตุการณ์ล่าสุด)
create table if not exists public.collection_events (
  id          uuid primary key default gen_random_uuid(),
  round_id    uuid not null references public.collection_rounds(id) on delete cascade,
  bin_id      uuid not null references public.bins(id) on delete cascade,
  status      text not null check (status in ('pending','collected','failed','skipped')),
  reason      text,
  lat         double precision,
  lng         double precision,
  accuracy_m  real,
  created_at  timestamptz not null default now()
);
create index if not exists events_round_idx on public.collection_events (round_id, created_at);

-- ตำแหน่งรถระหว่างรอบ (ใช้แสดงตำแหน่งรถแบบเรียลไทม์)
create table if not exists public.truck_locations (
  id           bigserial primary key,
  round_id     uuid not null references public.collection_rounds(id) on delete cascade,
  lat          double precision not null,
  lng          double precision not null,
  accuracy_m   real,
  speed_mps    real,
  recorded_at  timestamptz not null default now()
);
create index if not exists truck_round_time_idx on public.truck_locations (round_id, recorded_at desc);

-- สถานะล่าสุดของทุกจุดในแต่ละรอบ
create or replace view public.round_bin_status as
select distinct on (e.round_id, e.bin_id)
  e.round_id, e.bin_id, e.status, e.reason, e.created_at
from public.collection_events e
order by e.round_id, e.bin_id, e.created_at desc;

-- ------------------------------------------------------------------
-- สิทธิ์การเข้าถึง (ต้นแบบเท่านั้น)
-- ตอนนี้ยังไม่มีระบบล็อกอิน จึงเปิดให้ anon อ่าน/เขียนได้
-- ก่อนใช้งานจริงต้องเปลี่ยนเป็นตาม role (พนักงาน / หัวหน้าฝ่าย) ด้วย Supabase Auth
-- ------------------------------------------------------------------
alter table public.routes            enable row level security;
alter table public.bins              enable row level security;
alter table public.collection_rounds enable row level security;
alter table public.collection_events enable row level security;
alter table public.truck_locations   enable row level security;

drop policy if exists proto_routes_all on public.routes;
create policy proto_routes_all on public.routes for all to anon, authenticated using (true) with check (true);
drop policy if exists proto_bins_all on public.bins;
create policy proto_bins_all on public.bins for all to anon, authenticated using (true) with check (true);
drop policy if exists proto_rounds_all on public.collection_rounds;
create policy proto_rounds_all on public.collection_rounds for all to anon, authenticated using (true) with check (true);
drop policy if exists proto_events_all on public.collection_events;
create policy proto_events_all on public.collection_events for all to anon, authenticated using (true) with check (true);
drop policy if exists proto_truck_all on public.truck_locations;
create policy proto_truck_all on public.truck_locations for all to anon, authenticated using (true) with check (true);

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.routes, public.bins, public.collection_rounds,
  public.collection_events, public.truck_locations to anon, authenticated;
grant select on public.round_bin_status to anon, authenticated;
grant usage, select on sequence public.truck_locations_id_seq to anon, authenticated;

-- ให้ view ใช้สิทธิ์ของผู้เรียก (Postgres 15+)
alter view public.round_bin_status set (security_invoker = true);

-- เส้นทางทดลองสำหรับปักจุดเองในพื้นที่ที่สะดวก
insert into public.routes (code, name, villages)
values ('TEST', 'เส้นทางทดลอง', null)
on conflict (code) do nothing;
