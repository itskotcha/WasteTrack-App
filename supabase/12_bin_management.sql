-- WasteTrack: หัวหน้าฝ่ายจัดการเส้นทางและจุดถังขยะ
-- S6 เส้นทาง · S7 แก้ลำดับจุด · S13 เพิ่มจุด · S14 ลบจุด · S15 ประวัติจุด · S19 แก้ไขจุด
-- รันหลัง 11 · รันซ้ำได้
--
-- แก้แล้วมีผลทันที (ยังไม่มีระบบร่าง/เผยแพร่) รถที่กำลังเก็บเห็นเมื่อโหลดเส้นทางใหม่
-- ลบจุด = ซ่อนถาวร (deleted_at) ไม่ลบแถวจริง เพราะรอบเก็บเก่ายังอ้างถึง
-- ทุกการเปลี่ยนแปลงบันทึกใน bin_edits พร้อมเหตุผลและผู้แก้

alter table public.bins add column if not exists deleted_at timestamptz;
alter table public.bin_edits add column if not exists reason text;

-- ระยะทาง (เมตร) แบบ haversine ไม่ต้องใช้ PostGIS
create or replace function public.st_distance_m(lat1 double precision, lng1 double precision,
                                                lat2 double precision, lng2 double precision)
returns double precision language sql immutable as $$
  select 2 * 6371008.8 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))
$$;

-- รายการเส้นทาง + จำนวนจุด + จำนวนจุดที่ยืนยันหมู่แล้ว
create or replace function public.supervisor_routes()
returns json language sql stable security definer set search_path = public as $$
  select case when not public.is_supervisor() then null else coalesce(json_agg(x order by x.code), '[]'::json) end
  from (
    select r.code, r.name, r.villages,
      count(b.*) filter (where b.deleted_at is null and b.active) as active,
      count(b.*) filter (where b.deleted_at is null and not b.active) as inactive,
      count(b.*) filter (where b.deleted_at is null and b.village_moo is not null) as moo_confirmed,
      max(e.created_at) as last_edit
    from public.routes r
    left join public.bins b on b.route_id = r.id
    left join public.bin_edits e on e.bin_id = b.id
    group by r.id
  ) x
$$;

-- จุดทั้งหมดของเส้นทาง (ยกเว้นที่ลบแล้ว)
create or replace function public.supervisor_route_bins(p_route text)
returns json language sql stable security definer set search_path = public as $$
  select case when not public.is_supervisor() then null else coalesce(json_agg(json_build_object(
      'id', b.id, 'code', b.code, 'seq', b.seq, 'lat', b.lat, 'lng', b.lng,
      'active', b.active, 'has_bin', b.has_bin, 'note', b.note,
      'village_moo', b.village_moo, 'village_moo_guess', b.village_moo_guess,
      'last_move_m', (
        select round(st_distance_m(e.old_lat, e.old_lng, e.new_lat, e.new_lng))
        from public.bin_edits e
        where e.bin_id = b.id and e.action = 'move' and e.created_at > now() - interval '7 days'
        order by e.created_at desc limit 1)
    ) order by b.seq), '[]'::json) end
  from public.bins b
  join public.routes r on r.id = b.route_id
  where r.code = p_route and b.deleted_at is null
$$;

-- เพิ่ม (ไม่มี id) หรือแก้ไขจุด
-- p: {id?, route, code, lat, lng, note, village_moo, active, after_seq?, reason}
create or replace function public.save_bin(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  old public.bins;
  rid uuid;
  bid uuid;
  nseq int;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  select id into rid from public.routes where code = p->>'route';
  if rid is null then raise exception 'ไม่พบเส้นทาง %', p->>'route'; end if;
  if nullif(trim(p->>'code'), '') is null then raise exception 'กรอกรหัสจุด'; end if;
  if exists (select 1 from public.bins where route_id = rid and code = trim(p->>'code')
             and id is distinct from (p->>'id')::uuid) then
    raise exception 'รหัสจุด % ซ้ำในเส้นทางนี้', trim(p->>'code');
  end if;

  if p->>'id' is null then
    -- แทรกต่อจากลำดับที่เลือก (ไม่เลือก = ท้ายเส้นทาง)
    nseq := coalesce((p->>'after_seq')::int,
                     (select max(seq) from public.bins where route_id = rid and deleted_at is null), 0) + 1;
    update public.bins set seq = seq + 1 where route_id = rid and seq >= nseq;
    insert into public.bins (route_id, code, seq, lat, lng, note, village_moo, active, has_bin)
    values (rid, trim(p->>'code'), nseq, (p->>'lat')::double precision, (p->>'lng')::double precision,
            nullif(trim(p->>'note'), ''), nullif(p->>'village_moo', ''),
            coalesce((p->>'active')::boolean, true), true)
    returning id into bid;
    insert into public.bin_edits (bin_id, action, source, new_lat, new_lng, new_data, reason, edited_by)
    values (bid, 'add', case when public.is_admin() then 'admin' else 'supervisor' end,
            (p->>'lat')::double precision, (p->>'lng')::double precision,
            jsonb_build_object('code', trim(p->>'code'), 'seq', nseq, 'route', p->>'route',
                               'village_moo', p->>'village_moo', 'note', p->>'note'),
            nullif(trim(p->>'reason'), ''), auth.uid());
    return bid;
  end if;

  select * into old from public.bins where id = (p->>'id')::uuid and deleted_at is null for update;
  if old.id is null then raise exception 'ไม่พบจุดนี้'; end if;

  update public.bins set
    route_id = rid,
    code = trim(p->>'code'),
    lat = (p->>'lat')::double precision,
    lng = (p->>'lng')::double precision,
    note = nullif(trim(p->>'note'), ''),
    village_moo = nullif(p->>'village_moo', ''),
    active = coalesce((p->>'active')::boolean, old.active)
  where id = old.id;
  -- ย้ายเส้นทาง: ไปต่อท้ายเส้นทางใหม่
  if rid <> old.route_id then
    update public.bins set seq = coalesce((select max(seq) from public.bins
      where route_id = rid and deleted_at is null and id <> old.id), 0) + 1
    where id = old.id;
  end if;

  insert into public.bin_edits (bin_id, action, source, old_lat, old_lng, new_lat, new_lng, old_data, new_data, reason, edited_by)
  values (old.id,
          case when old.lat <> (p->>'lat')::double precision or old.lng <> (p->>'lng')::double precision then 'move' else 'edit' end,
          case when public.is_admin() then 'admin' else 'supervisor' end,
          old.lat, old.lng, (p->>'lat')::double precision, (p->>'lng')::double precision,
          jsonb_build_object('code', old.code, 'route_id', old.route_id, 'note', old.note,
                             'village_moo', old.village_moo, 'active', old.active),
          jsonb_build_object('code', trim(p->>'code'), 'route', p->>'route', 'note', p->>'note',
                             'village_moo', p->>'village_moo', 'active', (p->>'active')::boolean),
          nullif(trim(p->>'reason'), ''), auth.uid());
  return old.id;
end;
$$;

-- ลบจุด (ซ่อนถาวร) พร้อมเหตุผล แล้วเลื่อนลำดับจุดถัดไปขึ้นมา
create or replace function public.delete_bin(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare b public.bins;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  if nullif(trim(p_reason), '') is null then raise exception 'ต้องระบุเหตุผล'; end if;
  select * into b from public.bins where id = p_id and deleted_at is null for update;
  if b.id is null then raise exception 'ไม่พบจุดนี้'; end if;
  update public.bins set deleted_at = now(), active = false, seq = -abs(seq) where id = b.id;
  update public.bins set seq = seq - 1 where route_id = b.route_id and deleted_at is null and seq > b.seq;
  insert into public.bin_edits (bin_id, action, source, old_lat, old_lng, old_data, reason, edited_by)
  values (b.id, 'delete', case when public.is_admin() then 'admin' else 'supervisor' end,
          b.lat, b.lng, jsonb_build_object('code', b.code, 'seq', b.seq), trim(p_reason), auth.uid());
end;
$$;

-- เรียงลำดับใหม่ทั้งเส้นทาง (p_ids ตามลำดับใหม่)
create or replace function public.reorder_bins(p_route text, p_ids uuid[])
returns int language plpgsql security definer set search_path = public as $$
declare
  rid uuid;
  changed int := 0;
  r record;
begin
  if not public.is_supervisor() then
    raise exception 'ต้องเข้าสู่ระบบเป็นหัวหน้าฝ่าย' using errcode = '42501';
  end if;
  select id into rid from public.routes where code = p_route;
  if (select count(*) from public.bins where route_id = rid and deleted_at is null) <> cardinality(p_ids) then
    raise exception 'รายการจุดไม่ครบ โหลดเส้นทางใหม่แล้วลองอีกครั้ง';
  end if;
  for r in
    select b.id, b.seq as old_seq, x.n as new_seq
    from unnest(p_ids) with ordinality x(id, n)
    join public.bins b on b.id = x.id and b.route_id = rid and b.deleted_at is null
    where b.seq <> x.n
  loop
    update public.bins set seq = r.new_seq where id = r.id;
    insert into public.bin_edits (bin_id, action, source, old_data, new_data, edited_by)
    values (r.id, 'reorder', case when public.is_admin() then 'admin' else 'supervisor' end,
            jsonb_build_object('seq', r.old_seq), jsonb_build_object('seq', r.new_seq), auth.uid());
    changed := changed + 1;
  end loop;
  return changed;
end;
$$;

-- ประวัติของจุด (ใหม่สุดก่อน) พร้อมชื่อผู้แก้
create or replace function public.bin_history(p_bin uuid)
returns json language sql stable security definer set search_path = public as $$
  select case when not public.is_supervisor() then null else coalesce(json_agg(json_build_object(
      'action', e.action, 'source', e.source, 'reason', e.reason,
      'old_lat', e.old_lat, 'old_lng', e.old_lng, 'new_lat', e.new_lat, 'new_lng', e.new_lng,
      'old_data', e.old_data, 'new_data', e.new_data, 'created_at', e.created_at,
      'by', coalesce(s.display_name, case when e.source = 'location_request' then 'อนุมัติคำขอจากรถ' end)
    ) order by e.created_at desc, e.id desc), '[]'::json) end
  from public.bin_edits e
  left join public.staff_profiles s on s.user_id = e.edited_by
  where e.bin_id = p_bin
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'supervisor_routes()', 'supervisor_route_bins(text)', 'save_bin(jsonb)',
    'delete_bin(uuid, text)', 'reorder_bins(text, uuid[])', 'bin_history(uuid)']
  loop
    execute format('revoke all on function public.%s from public', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
