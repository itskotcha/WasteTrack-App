-- WasteTrack: บัญชีเจ้าหน้าที่ (S1 · เข้าสู่ระบบหัวหน้างาน)
-- รันหลัง 07 · รันซ้ำได้
--
-- เข้าสู่ระบบด้วยอีเมล + รหัสผ่านของ Supabase Auth
-- สร้างผู้ใช้ที่ Supabase Dashboard > Authentication > Users > Add user
-- แล้วเพิ่มแถวใน staff_profiles เพื่อบอกว่าเป็นใคร ทำหน้าที่อะไร
--
-- role:     supervisor = หัวหน้าฝ่าย (หน้า S2–S19) · counter = เจ้าหน้าที่หน้าเคาน์เตอร์ (หน้า C1)
-- is_admin: ผู้ดูแลระบบ (ผู้พัฒนาช่วงทดสอบ) เห็นเมนูเพิ่ม เช่น ยืนยันหมู่ของจุด แก้เส้นทาง ชื่อหมู่บ้าน
--           ปิดได้ตอนส่งมอบระบบ โดยไม่ต้องแก้แอป

create table if not exists public.staff_profiles (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  display_name text not null,
  role         text not null check (role in ('supervisor', 'counter')),
  is_admin     boolean not null default false,
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

alter table public.staff_profiles enable row level security;
revoke all on public.staff_profiles from anon;
grant select on public.staff_profiles to authenticated;

-- อ่านได้เฉพาะแถวของตัวเอง (แก้สิทธิ์ทำที่ Dashboard / SQL เท่านั้น)
drop policy if exists staff_profiles_self on public.staff_profiles;
create policy staff_profiles_self on public.staff_profiles
  for select to authenticated using (user_id = auth.uid());

-- ใช้ใน RLS ของตารางอื่นในขั้นถัดไป
create or replace function public.is_supervisor()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.staff_profiles
    where user_id = auth.uid() and active and (role = 'supervisor' or is_admin)
  )
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.staff_profiles where user_id = auth.uid() and active and is_admin
  )
$$;

revoke all on function public.is_supervisor() from public;
revoke all on function public.is_admin() from public;
grant execute on function public.is_supervisor() to authenticated;
grant execute on function public.is_admin() to authenticated;

-- ตัวอย่างเพิ่มบัญชี (แทนอีเมลจริง):
-- insert into public.staff_profiles (user_id, display_name, role, is_admin)
-- select id, 'กชพร วงศ์ใหญ่', 'supervisor', true from auth.users where email = '...';
