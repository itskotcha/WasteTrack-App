-- WasteTrack: ตารางงานตามวันทำงานของหน่วยงาน (แทนแบบเดิมใน 15)
-- รันหลัง 18 · รันซ้ำได้
--
-- - ออกงานเฉพาะวันทำงาน (work_weekdays, ISO: 1=จ. … 7=อา.) ค่าเริ่มต้น จ.–ศ. (เสาร์และอาทิตย์ไม่ออกงาน)
-- - วันทำงานแต่ละวันมีเส้นทางของตัวเอง: วน Day1 → Day5 นับเฉพาะวันทำงาน เริ่ม Day1 ที่ schedule_anchor
-- - วันหยุดราชการ (holidays) ที่ตรงวันทำงาน: เส้นทางของวันนั้นไม่เลื่อนวันอื่น แต่ค้างไว้
--   วันทำงานถัดไปเก็บของวันตัวเองให้เสร็จก่อน แล้วเก็บรอบที่ค้างต่อ (วันละ 1 รอบ ตามลำดับ)
--   เช่น ศ. หยุด → จ. เก็บ จ. แล้วต่อด้วย ศ.
--   เช่น จ. หยุด → อ. เก็บ อ. แล้วต่อด้วย จ. · จ.+อ. หยุด → พ. เก็บ พ.+จ. และ พฤ. เก็บ พฤ.+อ.
-- - รถหลายคัน: คันที่ k (เรียงตามทะเบียน) เลื่อนไป k เส้นทาง · แก้รายช่องได้ใน schedule_overrides

-- Day1 = จ. … Day5 = ศ. (30 พ.ย. 2569 เป็นวันจันทร์) แก้ได้ในหน้าตารางงาน
update public.app_settings
   set data = data || jsonb_build_object('work_weekdays', jsonb_build_array(1, 2, 3, 4, 5))
 where id = 1 and (not (data ? 'work_weekdays') or data->'work_weekdays' = '[1, 2, 3, 4, 6]'::jsonb);
update public.app_settings
   set data = data || jsonb_build_object('schedule_anchor', '2026-11-30')
 where id = 1 and data->>'schedule_anchor' = '2026-12-01';

create or replace function public.schedule_range(p_from date, p_to date)
returns json language plpgsql stable security definer set search_path = public as $$
declare
  s        jsonb;
  v_anchor date;
  v_routes text[];
  r        int;
  v_work   int[];
  v_start  text;
  v_first  date := p_from - 42;      -- ย้อนไปดูรอบที่ค้างก่อนช่วงที่ขอ
  n0       int;
  n        int;
  car      record;
  d        date;
  v_route  text;
  v_ov     text;
  is_h     boolean;
  queue    jsonb;
  mk       jsonb;
  jobs     jsonb := '{}'::jsonb;     -- วัน → งานของรถแต่ละคัน
  deferred jsonb := '{}'::jsonb;     -- วันหยุด → รอบที่ค้างของรถแต่ละคัน (และไปเก็บวันไหน)
  result   jsonb := '[]'::jsonb;
  h_name   text;
begin
  select data into s from public.app_settings where id = 1;
  v_anchor := coalesce((s->>'schedule_anchor')::date, p_from);
  v_routes := array(select jsonb_array_elements_text(coalesce(s->'schedule_routes', '["Day1"]'::jsonb)));
  r := greatest(cardinality(v_routes), 1);
  v_work := array(select (jsonb_array_elements_text(coalesce(s->'work_weekdays', '[]'::jsonb)))::int);
  if cardinality(v_work) = 0 then v_work := array[1, 2, 3, 4, 5]; end if;
  v_start := coalesce(s->>'schedule_start', '03:00');

  -- ลำดับวันทำงานของวันแรก นับจากวันเริ่ม Day1
  if v_first >= v_anchor then
    select count(*) into n0 from generate_series(v_anchor, v_first - 1, interval '1 day') g
     where extract(isodow from g)::int = any(v_work);
  else
    select -count(*) into n0 from generate_series(v_first, v_anchor - 1, interval '1 day') g
     where extract(isodow from g)::int = any(v_work);
  end if;

  for car in
    select v.id::text as vkey, v.plate, (row_number() over (order by v.plate) - 1)::int as k
      from public.vehicles v where v.active
    union all
    select '*', null, 0 where not exists (select 1 from public.vehicles where active)
  loop
    n := n0;
    queue := '[]'::jsonb;
    d := v_first;
    while d <= p_to loop
      if extract(isodow from d)::int = any(v_work) then
        is_h := exists (select 1 from public.holidays h where h.day = d);
        select o.route_code into v_ov from public.schedule_overrides o where o.day = d and o.vehicle_key = car.vkey;
        v_route := coalesce(v_ov, v_routes[1 + (((n + car.k) % r) + r) % r]);
        if is_h then
          queue := queue || jsonb_build_array(jsonb_build_object('route', v_route, 'for_day', d));
          deferred := jsonb_set(deferred, array[d::text],
                        coalesce(deferred->(d::text), '{}'::jsonb)
                        || jsonb_build_object(car.vkey, jsonb_build_object('route', v_route, 'to_day', null)));
        else
          mk := null;
          if jsonb_array_length(queue) > 0 then
            mk := queue->0;
            queue := queue - 0;
            deferred := jsonb_set(deferred, array[mk->>'for_day', car.vkey, 'to_day'], to_jsonb(d), true);
          end if;
          if d >= p_from then
            jobs := jsonb_set(jobs, array[d::text],
                      coalesce(jobs->(d::text), '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                        'vehicle_key', car.vkey, 'plate', car.plate, 'k', car.k,
                        'route', v_route, 'override', v_ov is not null, 'makeup', mk)));
          end if;
        end if;
        n := n + 1;
      end if;
      d := d + 1;
    end loop;
  end loop;

  for d in select g::date from generate_series(p_from, p_to, interval '1 day') g loop
    select h.name into h_name from public.holidays h where h.day = d;
    result := result || jsonb_build_array(jsonb_build_object(
      'day', d,
      'off', not (extract(isodow from d)::int = any(v_work)),
      'holiday', exists (select 1 from public.holidays h where h.day = d),
      'holiday_name', h_name,
      'jobs', coalesce((select jsonb_agg(x order by (x->>'k')::int) from jsonb_array_elements(jobs->(d::text)) x), '[]'::jsonb),
      'deferred', coalesce((select jsonb_agg(jsonb_build_object('vehicle_key', e.key) || e.value)
                              from jsonb_each(deferred->(d::text)) e), '[]'::jsonb)
    ));
  end loop;

  return json_build_object(
    'anchor', v_anchor,
    'routes', to_json(v_routes),
    'start_time', v_start,
    'work_weekdays', to_json(v_work),
    'days', result
  );
end;
$$;

revoke all on function public.schedule_range(date, date) from public;
grant execute on function public.schedule_range(date, date) to anon, authenticated;
