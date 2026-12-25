-- M11 งานแก้ไขปัญหา · M12 รายงานผลการแก้ไข
-- เรื่องแจ้งที่หัวหน้างานมอบหมายให้เส้นทาง (S17) → มือถือประจำรถเห็นงาน → ถ่ายรูปหลังแก้ไข แล้วปิดเรื่อง
-- รันหลัง 21 · รันซ้ำได้

alter table public.complaints
  add column if not exists resolution_photos text[] not null default '{}',   -- รูปหลังแก้ไข (bucket complaint-photos)
  add column if not exists resolved_vehicle  uuid references public.vehicles(id) on delete set null;

-- งานที่ยังไม่ปิด (ไม่ส่งข้อมูลส่วนตัวของผู้แจ้ง เช่น เลขบัตร เบอร์โทร)
create or replace function public.truck_jobs(p_device_id text)
returns json language plpgsql stable security definer set search_path = public as $$
declare v public.vehicles;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then
    raise exception 'เครื่องนี้ยังไม่ได้ผูกกับรถ หรือหัวหน้างานยกเลิกแล้ว' using errcode = '42501';
  end if;
  return coalesce((
    select json_agg(json_build_object(
      'id', c.id, 'case_no', c.case_no, 'type', c.type, 'detail', c.detail,
      'place', c.place, 'site_address', c.site_address, 'village_no', c.village_no,
      'lat', c.lat, 'lng', c.lng, 'route', c.assigned_route, 'note', c.assign_note,
      'assigned_at', c.assigned_at, 'photo_count', coalesce(array_length(c.photos, 1), 0),
      'near_bin', (
        select b.code from public.bins b join public.routes r on r.id = b.route_id
         where r.code = c.assigned_route and b.deleted_at is null and b.active
           and c.lat is not null
         order by public.st_distance_m(c.lat, c.lng, b.lat, b.lng) limit 1)
    ) order by c.assigned_at)
    from public.complaints c
    where c.status = 'assigned'), '[]'::json);
end;
$$;

-- ปิดเรื่องจากมือถือประจำรถ ต้องมีรูปหลังแก้ไขอย่างน้อย 1 รูป (อัปโหลดไว้ใน resolutions/<id>/...)
create or replace function public.truck_resolve_complaint(p_device_id text, p_id uuid, p_note text, p_photos text[])
returns void language plpgsql security definer set search_path = public as $$
declare v public.vehicles;
begin
  select * into v from public.vehicles where device_id = p_device_id and active;
  if v.id is null then
    raise exception 'เครื่องนี้ยังไม่ได้ผูกกับรถ หรือหัวหน้างานยกเลิกแล้ว' using errcode = '42501';
  end if;
  if coalesce(array_length(p_photos, 1), 0) = 0 then
    raise exception 'ต้องมีรูปหลังแก้ไขอย่างน้อย 1 รูป';
  end if;
  if exists (select 1 from unnest(p_photos) p where p not like 'resolutions/' || p_id::text || '/%') then
    raise exception 'รูปไม่ถูกต้อง';
  end if;
  update public.complaints
     set status = 'resolved', resolved_at = now(), resolution_note = nullif(trim(p_note), ''),
         resolution_photos = p_photos, resolved_vehicle = v.id
   where id = p_id and status = 'assigned';
  if not found then raise exception 'เรื่องนี้ปิดแล้ว หรือไม่ได้มอบหมายแล้ว'; end if;
end;
$$;

revoke all on function public.truck_jobs(text) from public;
grant execute on function public.truck_jobs(text) to anon, authenticated;
revoke all on function public.truck_resolve_complaint(text, uuid, text, text[]) from public;
grant execute on function public.truck_resolve_complaint(text, uuid, text, text[]) to anon, authenticated;
