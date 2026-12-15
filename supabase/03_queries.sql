-- คำสั่งดูผลหลังทดสอบ (วางใน SQL Editor ทีละชุด)

-- 1) ความคืบหน้าของแต่ละรอบ
select r.code, cr.id as round_id, cr.started_at at time zone 'Asia/Bangkok' as started,
       count(b.id) filter (where b.active) as total_points,
       count(s.bin_id) filter (where s.status = 'collected') as collected,
       count(s.bin_id) filter (where s.status = 'failed')    as failed,
       count(s.bin_id) filter (where s.status = 'skipped')   as skipped
from public.collection_rounds cr
join public.routes r on r.id = cr.route_id
join public.bins b on b.route_id = r.id
left join public.round_bin_status s on s.round_id = cr.id and s.bin_id = b.id
group by r.code, cr.id, cr.started_at
order by cr.started_at desc;

-- 2) ตำแหน่งล่าสุดของรถในแต่ละรอบ
select distinct on (round_id) round_id, lat, lng, accuracy_m,
       recorded_at at time zone 'Asia/Bangkok' as at_time
from public.truck_locations
order by round_id, recorded_at desc;

-- 3) ความคลาดเคลื่อน GPS ตอนยืนยันจุด (ใช้ประกอบการเลือกรัศมี Geofence)
select count(*) as confirms,
       round(avg(accuracy_m)::numeric, 1) as avg_acc_m,
       percentile_cont(0.9) within group (order by accuracy_m) as p90_acc_m,
       max(accuracy_m) as max_acc_m
from public.collection_events
where status = 'collected' and accuracy_m is not null;

-- 4) ระยะจากตำแหน่งที่กดยืนยันถึงจุดถัง (เมตร, Haversine) ต่อการยืนยันแต่ละครั้ง
select b.code, e.status, e.accuracy_m,
       round((2 * 6371000 * asin(sqrt(
         power(sin(radians(e.lat - b.lat) / 2), 2) +
         cos(radians(b.lat)) * cos(radians(e.lat)) *
         power(sin(radians(e.lng - b.lng) / 2), 2))))::numeric, 1) as distance_m,
       e.created_at at time zone 'Asia/Bangkok' as at_time
from public.collection_events e
join public.bins b on b.id = e.bin_id
where e.lat is not null
order by e.created_at desc;
