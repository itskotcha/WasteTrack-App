-- WasteTrack: ตารางงาน (S10)
-- รันหลัง 14 · รันซ้ำได้
--
-- รอบประจำ: วน Day1 → Day5 นับเฉพาะวันทำงาน (วันงดเก็บไม่นับ เส้นทางที่เหลือเลื่อนไปวันถัดไป)
-- เริ่มนับ Day1 ที่ schedule_anchor · รถหลายคัน: คันที่ k (เรียงตามทะเบียน) เลื่อนไป k เส้นทาง
-- แก้รายช่องได้ใน schedule_overrides

update public.app_settings set data = jsonb_build_object(
  'schedule_anchor', '2026-12-01',
  'schedule_routes', jsonb_build_array('Day1', 'Day2', 'Day3', 'Day4', 'Day5'),
  'schedule_start', '03:00'
) || data where id = 1;

create table if not exists public.holidays (
  day         date primary key,
  name        text,
  created_by  uuid references auth.users (id),
  created_at  timestamptz not null default now()
);
alter table public.holidays enable row level security;
grant select on public.holidays to anon, authenticated;
drop policy if exists holidays_read on public.holidays;
create policy holidays_read on public.holidays for select to anon, authenticated using (true);

create table if not exists public.schedule_overrides (
  day          date not null,
  vehicle_key  text not null,          -- vehicles.id หรือ '*' (ยังไม่มีรถในระบบ)
  route_code   text not null,
  created_by   uuid references auth.users (id),
  created_at   timestamptz not null default now(),
  primary key (day, vehicle_key)
);
alter table public.schedule_overrides enable row level security;
grant select on public.schedule_overrides to anon, authenticated;
drop policy if exists schedule_overrides_read on public.schedule_overrides;
create policy schedule_overrides_read on public.schedule_overrides for select to anon, authenticated using (true);

-- ตารางงานช่วงวันที่ (มือถือประจำรถใช้ดูเส้นทางของวันได้ จึงเปิดให้อ่านโดยไม่ล็อกอิน)
create or replace function public.schedule_range(p_from date, p_to date)
returns json language sql stable security definer set search_path = public as $$
  with cfg as (
    select (data->>'schedule_anchor')::date as anchor,
           array(select jsonb_array_elements_text(data->'schedule_routes')) as routes,
           data->>'schedule_start' as start_time
    from public.app_settings where id = 1
  ),
  cars as (
    select v.id::text as vkey, v.plate, row_number() over (order by v.plate) - 1 as k
    from public.vehicles v where v.active
    union all
    select '*', null, 0 where not exists (select 1 from public.vehicles where active)
  ),
  days as (
    select d::date as day, h.name as holiday, h.day is not null as is_holiday
    from generate_series(p_from, p_to, interval '1 day') d
    left join public.holidays h on h.day = d::date
  ),
  idx as (
    select dd.*, case
      when dd.day >= c.anchor then
        (dd.day - c.anchor) - (select count(*) from public.holidays h where h.day >= c.anchor and h.day < dd.day)
      else
        -((c.anchor - dd.day) - (select count(*) from public.holidays h where h.day >= dd.day and h.day < c.anchor))
      end as n
    from days dd, cfg c
  )
  select json_build_object(
    'anchor', (select anchor from cfg),
    'routes', (select to_json(routes) from cfg),
    'start_time', (select start_time from cfg),
    'days', coalesce(json_agg(json_build_object(
      'day', i.day, 'holiday', i.is_holiday, 'holiday_name', i.holiday,
      'jobs', case when i.is_holiday then '[]'::json else (
        select json_agg(json_build_object(
          'vehicle_key', ca.vkey, 'plate', ca.plate,
          'route', coalesce(o.route_code,
                            (select routes[1 + (((i.n + ca.k) % cardinality(routes)) + cardinality(routes)) % cardinality(routes)] from cfg)),
          'override', o.route_code is not null
        ) order by ca.k)
        from cars ca
        left join public.schedule_overrides o on o.day = i.day and o.vehicle_key = ca.vkey
      ) end
    ) order by i.day), '[]'::json)
  )
  from idx i
$$;

create or replace function public.set_holiday(p_day date, p_name text default null, p_on boolean default true)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  if p_on then
    insert into public.holidays (day, name, created_by) values (p_day, nullif(trim(p_name), ''), auth.uid())
    on conflict (day) do update set name = excluded.name;
  else
    delete from public.holidays where day = p_day;
  end if;
end;
$$;

-- p_route = null คือกลับไปใช้รอบประจำ
create or replace function public.set_schedule_override(p_day date, p_vehicle_key text, p_route text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  if p_route is null then
    delete from public.schedule_overrides where day = p_day and vehicle_key = p_vehicle_key;
  else
    insert into public.schedule_overrides (day, vehicle_key, route_code, created_by)
    values (p_day, p_vehicle_key, p_route, auth.uid())
    on conflict (day, vehicle_key) do update set route_code = excluded.route_code, created_by = excluded.created_by;
  end if;
end;
$$;

revoke all on function public.schedule_range(date, date) from public;
grant execute on function public.schedule_range(date, date) to anon, authenticated;
revoke all on function public.set_holiday(date, text, boolean) from public;
grant execute on function public.set_holiday(date, text, boolean) to authenticated;
revoke all on function public.set_schedule_override(date, text, text) from public;
grant execute on function public.set_schedule_override(date, text, text) to authenticated;
