-- WasteTrack: C1 เคาน์เตอร์ บันทึกเรื่องแทนประชาชน
-- รันหลัง 23 · รันซ้ำได้

alter table public.complaints add column if not exists recorded_by uuid references auth.users(id);

-- ช่องทาง counter ต้องมาจากเจ้าหน้าที่เท่านั้น (แอปประชาชนส่งได้แค่ citizen_app)
do $$
declare d text;
begin
  select pg_get_functiondef('public.submit_report(jsonb)'::regprocedure) into d;
  if position('coalesce(p->>''channel'', ''citizen_app'')' in d) > 0 then
    execute replace(d, 'coalesce(p->>''channel'', ''citizen_app'')', '''citizen_app''');
  end if;
end $$;

-- บัญชีเจ้าหน้าที่เคาน์เตอร์ (หรือหัวหน้าฝ่าย) ที่ล็อกอินอยู่
create or replace function public.is_counter_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff_profiles s
                  where s.user_id = auth.uid() and s.active and s.role in ('counter', 'supervisor'));
$$;
revoke all on function public.is_counter_staff() from public, anon;
grant execute on function public.is_counter_staff() to authenticated;

-- บันทึกเรื่องที่ประชาชนมาแจ้งที่ อบต. (ไม่ต้องใช้เลขบัตร)
create or replace function public.counter_submit_report(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  r public.complaints;
  t text := nullif(trim(p->>'reporter'), '');
  ph text := nullif(trim(p->>'phone'), '');
begin
  if not public.is_counter_staff() then raise exception 'ต้องเข้าสู่ระบบเจ้าหน้าที่ก่อน'; end if;
  if t is null then raise exception 'กรอกชื่อผู้แจ้ง'; end if;
  if ph is null then raise exception 'กรอกเบอร์โทร'; end if;
  if coalesce(p->>'type', '') not in ('litter', 'broken_bin', 'roadside', 'other') then
    raise exception 'เลือกประเภทปัญหา';
  end if;

  insert into public.complaints (
    type, detail, route_code, place, lat, lng, photos, channel,
    reporter, phone, village_no, recorded_by
  ) values (
    p->>'type', nullif(trim(p->>'detail'), ''), nullif(p->>'route', ''), p->>'place',
    (p->>'lat')::double precision, (p->>'lng')::double precision,
    '{}', 'counter', t, ph, nullif(trim(p->>'village_no'), ''), auth.uid()
  )
  returning * into r;
  return json_build_object('id', r.id, 'case_no', r.case_no, 'created_at', r.created_at);
end;
$$;
revoke all on function public.counter_submit_report(jsonb) from public, anon;
grant execute on function public.counter_submit_report(jsonb) to authenticated;

-- เรื่องที่บันทึกที่เคาน์เตอร์วันนี้ (เวลาไทย)
create or replace function public.counter_today()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_counter_staff() then raise exception 'ต้องเข้าสู่ระบบเจ้าหน้าที่ก่อน'; end if;
  return coalesce((
    select json_agg(json_build_object(
             'id', c.id, 'case_no', c.case_no, 'created_at', c.created_at,
             'type', c.type, 'reporter', c.reporter, 'phone', c.phone,
             'village_no', c.village_no, 'detail', c.detail, 'place', c.place,
             'lat', c.lat, 'lng', c.lng, 'status', c.status)
           order by c.created_at desc)
      from public.complaints c
     where c.channel = 'counter'
       and (c.created_at at time zone 'Asia/Bangkok')::date = (now() at time zone 'Asia/Bangkok')::date
  ), '[]'::json);
end;
$$;
revoke all on function public.counter_today() from public, anon;
grant execute on function public.counter_today() to authenticated;
