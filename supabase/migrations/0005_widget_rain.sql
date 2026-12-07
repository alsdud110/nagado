-- 0005: 위젯용 강수량(pcp, mm/h)을 시간별 응답에 추가. 0001·0003 의 두 함수를 같은 내용으로 다시 만들고 'pcp' 한 칸만 더한다.
-- 여러 번 실행해도 안전(create or replace).

create or replace function public.today_conditions(p_region text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with r as (
    select * from regions where name = p_region and length(p_region) <= 20
  ),
  d as (
    select (now() at time zone 'Asia/Seoul')::date as day
  ),
  h as (
    select h.ts, h.temp, h.pop, h.pty, h.pcp_mm, h.wind, h.humidity,
           (select u.uv from uv_hourly u where u.area_no = r.area_no and u.ts = h.ts) as uv
    from r, d, hourly h
    where h.nx = r.nx and h.ny = r.ny
      and h.ts >= (d.day::timestamp at time zone 'Asia/Seoul')
      and h.ts <  ((d.day + 1)::timestamp at time zone 'Asia/Seoul')
  )
  select case when not exists (select 1 from r) then null else jsonb_build_object(
    'region', (select name from r),
    'hours',  coalesce((select jsonb_agg(jsonb_build_object(
                 'hour', extract(hour from h.ts at time zone 'Asia/Seoul')::int,
                 'temp', h.temp, 'pop', h.pop, 'pty', h.pty, 'pcp', h.pcp_mm, 'wind', h.wind,
                 'humidity', h.humidity, 'uv', h.uv) order by h.ts) from h), '[]'::jsonb),
    'air',    (select jsonb_build_object('pm10', a.pm10, 'pm25', a.pm25, 'time', a.data_time)
               from r join air_now a on a.station_name = r.station_name),
    'sun',    (select jsonb_build_object('sunrise', s.sunrise, 'sunset', s.sunset)
               from r, d, sun_daily s where s.region = r.name and s.day = d.day),
    'pollen', (select jsonb_build_object('pine', p.pine, 'oak', p.oak, 'weeds', p.weeds)
               from r, d, pollen_daily p where p.area_no = r.area_no and p.day = d.day),
    'updated_at', (select max(h2.updated_at) from r, hourly h2 where h2.nx = r.nx and h2.ny = r.ny)
  ) end;
$$;

revoke all on function public.today_conditions(text) from public;
grant execute on function public.today_conditions(text) to anon, authenticated;

create or replace function public.spot_conditions(p_nx int, p_ny int, p_area text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  a        areas;
  s        spots;
  v_day    date := (now() at time zone 'Asia/Seoul')::date;
  v_fresh  boolean;
  v_busy   int;
  v_url    text;
  v_secret text;
  v_hours  jsonb;
begin
  if p_area is null or p_area !~ '^[0-9]{10}$' or p_nx is null or p_ny is null then
    return null;
  end if;
  select * into a from areas where area_no = p_area;
  if not found
     or p_nx not between a.nx_min - 1 and a.nx_max + 1
     or p_ny not between a.ny_min - 1 and a.ny_max + 1 then
    return null;
  end if;

  insert into spots (nx, ny, area_no) values (p_nx, p_ny, p_area)
  on conflict (nx, ny, area_no) do update set last_seen_at = now()
  returning * into s;

  select coalesce(max(h.updated_at) > now() - interval '60 minutes', false) into v_fresh
  from hourly h where h.nx = p_nx and h.ny = p_ny;

  if not v_fresh and (s.collect_requested_at is null or s.collect_requested_at < now() - interval '5 minutes') then
    select count(*) into v_busy from spots where collect_requested_at > now() - interval '1 hour';
    select decrypted_secret into v_url from vault.decrypted_secrets where name = 'nagado_collect_url';
    select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'nagado_collect_secret';
    if v_busy < 300 and v_url is not null and v_url not like '%<PROJECT_REF>%' and v_secret is not null then
      update spots set collect_requested_at = now() where nx = p_nx and ny = p_ny and area_no = p_area;
      perform net.http_post(
        url := v_url,
        headers := jsonb_build_object('Content-Type', 'application/json', 'x-collect-secret', v_secret),
        body := jsonb_build_object('spot', jsonb_build_object('nx', p_nx, 'ny', p_ny, 'area_no', p_area)),
        timeout_milliseconds := 60000
      );
    end if;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'hour', extract(hour from h.ts at time zone 'Asia/Seoul')::int,
           'temp', h.temp, 'pop', h.pop, 'pty', h.pty, 'pcp', h.pcp_mm, 'wind', h.wind, 'humidity', h.humidity,
           'uv', (select u.uv from uv_hourly u where u.area_no = p_area and u.ts = h.ts)
         ) order by h.ts), '[]'::jsonb)
    into v_hours
  from hourly h
  where h.nx = p_nx and h.ny = p_ny
    and h.ts >= (v_day::timestamp at time zone 'Asia/Seoul')
    and h.ts <  ((v_day + 1)::timestamp at time zone 'Asia/Seoul');

  return jsonb_build_object(
    'region',  a.sgg,
    'pending', jsonb_array_length(v_hours) = 0,
    'hours',   v_hours,
    'air',     (select jsonb_build_object('pm10', x.pm10, 'pm25', x.pm25, 'time', x.data_time)
                from air_now x where x.station_name = s.station_name),
    'sun',     (select jsonb_build_object('sunrise', g.sunrise, 'sunset', g.sunset)
                from sun_grid g where g.nx = p_nx and g.ny = p_ny and g.day = v_day),
    'pollen',  (select jsonb_build_object('pine', p.pine, 'oak', p.oak, 'weeds', p.weeds)
                from pollen_daily p where p.area_no = p_area and p.day = v_day),
    'updated_at', (select max(h2.updated_at) from hourly h2 where h2.nx = p_nx and h2.ny = p_ny)
  );
end;
$$;

revoke all on function public.spot_conditions(int, int, text) from public;
grant execute on function public.spot_conditions(int, int, text) to anon, authenticated;
