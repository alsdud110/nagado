-- 나가도 돼? — 현재 위치(동 단위)용: 요청이 들어온 격자를 그때 받아 오는 구조.
-- 0001·0002 다음에 SQL Editor 에 통째로 붙여넣고 Run. 여러 번 실행해도 안전하다.
-- 그다음 0004_areas.sql(시군구 목록)을 실행한다.
--
-- 흐름
--   앱(현재 위치) → spot_conditions(격자 nx,ny, 시군구 코드)
--     1) 시군구 코드가 areas 에 있고 격자가 그 시군구 범위 안인지 확인(아니면 null)
--     2) spots 에 기록, 저장된 날씨가 1시간보다 오래됐으면 collect 함수를 그 한 곳만 즉시 호출(pg_net, 비동기)
--     3) 지금 있는 값을 돌려준다. 아직 없으면 pending=true → 앱이 몇 초 뒤 다시 묻는다.
--   서버는 동 이름도 좌표도 받지 않는다(5km 격자 + 시군구까지만 안다).
--
-- 남용 방지: 같은 곳은 5분에 한 번, 즉시 수집은 전체 1시간에 300곳까지. 넘으면 있는 값만 돌려준다.

-- ★ 한 곳만 바꾼다: <PROJECT_REF> = 대시보드 Project Settings > General > Project ID
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'nagado_collect_url') then
    perform vault.create_secret('https://<PROJECT_REF>.supabase.co/functions/v1/collect', 'nagado_collect_url');
  end if;
end $$;

create table if not exists public.areas (
  area_no text primary key,              -- 시군구 행정코드 10자리(동 코드 앞 5자리 + 00000)
  sido    text not null,
  sgg     text not null,
  nx_min  int not null, nx_max int not null,
  ny_min  int not null, ny_max int not null
);

create table if not exists public.spots (
  nx                   int  not null,
  ny                   int  not null,
  area_no              text not null references public.areas(area_no) on delete cascade,
  lat                  double precision,  -- 격자 중심(수집 함수가 채운다)
  lon                  double precision,
  station_name         text,
  station_alts         text[],
  created_at           timestamptz not null default now(),
  last_seen_at         timestamptz not null default now(),
  collect_requested_at timestamptz,
  primary key (nx, ny, area_no)
);
create index if not exists spots_collect_requested_at on public.spots (collect_requested_at);

-- 측정소 목록(하루 한 번 이상 갱신하지 않는다).
create table if not exists public.stations (
  name       text primary key,
  lat        double precision not null,
  lon        double precision not null,
  updated_at timestamptz not null default now()
);

-- 격자별 일출·일몰.
create table if not exists public.sun_grid (
  nx         int not null,
  ny         int not null,
  day        date not null,
  sunrise    text,
  sunset     text,
  updated_at timestamptz not null default now(),
  primary key (nx, ny, day)
);

alter table public.areas    enable row level security;
alter table public.spots    enable row level security;
alter table public.stations enable row level security;
alter table public.sun_grid enable row level security;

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
           'temp', h.temp, 'pop', h.pop, 'pty', h.pty, 'wind', h.wind, 'humidity', h.humidity,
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

-- 확인용(따로 실행):
--   select spot_conditions(62, 126, '1174000000');   -- 강동구. 처음엔 pending=true, 수십 초 뒤 다시 실행
--   select ran_at, ok, summary from collect_runs order by ran_at desc limit 3;
