-- 나가도 돼? — 공공데이터 캐시 테이블 + 앱용 조회 함수.
-- Supabase 대시보드 > SQL Editor 에 통째로 붙여넣고 Run. 여러 번 실행해도 안전하다.
--
-- 구조
--   regions       앱에서 고를 수 있는 동네(격자·행정코드·측정소)
--   hourly        기상청 단기예보/초단기실황 — 격자(nx,ny)별 시간값
--   uv_hourly     생활기상지수 자외선 — 행정코드별 시간값(3시간 단위를 시간으로 펼침)
--   air_now       에어코리아 측정소별 최신 측정값
--   pollen_daily  꽃가루농도위험지수 — 행정코드별 일자값
--   sun_daily     천문연 일출·일몰 — 동네별 일자값
--   collect_runs  수집 결과 기록(인증키는 절대 남기지 않는다)
--
-- 보안
--   - 모든 테이블 RLS 켜고 정책 없음 → 앱(anon)은 테이블을 직접 못 읽는다.
--   - 앱은 today_conditions(동네명) 함수 하나만 호출한다.
--   - 수집 함수 호출용 비밀값은 Vault 에서 자동 생성한다(사람이 볼 필요 없음).

create extension if not exists pg_cron;
create extension if not exists pg_net;

create table if not exists public.regions (
  name         text primary key,
  lat          double precision not null,
  lon          double precision not null,
  nx           int not null,
  ny           int not null,
  area_no      text not null,
  station_name text,                     -- 비어 있으면 수집 함수가 가장 가까운 도시대기 측정소로 채운다
  station_alts text[]                    -- 예비 측정소(가까운 순 3곳)
);

create table if not exists public.hourly (
  nx         int not null,
  ny         int not null,
  ts         timestamptz not null,       -- 정시
  temp       real,                       -- ℃
  pop        smallint,                   -- 강수확률 %
  pty        smallint,                   -- 0 없음 1 비 2 비/눈 3 눈 4 소나기 (실황 5~7 포함)
  pcp_mm     real,
  wind       real,                       -- m/s
  humidity   smallint,                   -- %
  observed   boolean not null default false, -- 실황값이면 true(예보가 덮어쓰지 않음)
  updated_at timestamptz not null default now(),
  primary key (nx, ny, ts)
);

create table if not exists public.uv_hourly (
  area_no    text not null,
  ts         timestamptz not null,
  uv         smallint,
  updated_at timestamptz not null default now(),
  primary key (area_no, ts)
);

create table if not exists public.air_now (
  station_name text primary key,
  data_time    text,
  pm10         smallint,
  pm25         smallint,
  updated_at   timestamptz not null default now()
);

create table if not exists public.pollen_daily (
  area_no    text not null,
  day        date not null,
  pine       smallint,                   -- 0 낮음 1 보통 2 높음 3 매우높음
  oak        smallint,
  weeds      smallint,
  updated_at timestamptz not null default now(),
  primary key (area_no, day)
);

create table if not exists public.sun_daily (
  region     text not null references public.regions(name) on delete cascade,
  day        date not null,
  sunrise    text,                       -- HHMM 또는 HHMMSS
  sunset     text,
  updated_at timestamptz not null default now(),
  primary key (region, day)
);

create table if not exists public.collect_runs (
  id      bigint generated always as identity primary key,
  ran_at  timestamptz not null default now(),
  ok      boolean not null,
  summary jsonb not null
);

alter table public.regions      enable row level security;
alter table public.hourly       enable row level security;
alter table public.uv_hourly    enable row level security;
alter table public.air_now      enable row level security;
alter table public.pollen_daily enable row level security;
alter table public.sun_daily    enable row level security;
alter table public.collect_runs enable row level security;

insert into public.regions (name, lat, lon, nx, ny, area_no) values
  ('강남구', 37.5172, 127.0473, 61, 126, '1168000000'),
  ('강동구', 37.5301, 127.1238, 62, 126, '1174000000'),
  ('강북구', 37.6396, 127.0257, 61, 128, '1130500000'),
  ('강서구', 37.5509, 126.8495, 58, 126, '1150000000'),
  ('관악구', 37.4784, 126.9516, 59, 125, '1162000000'),
  ('광진구', 37.5385, 127.0823, 62, 126, '1121500000'),
  ('구로구', 37.4955, 126.8875, 58, 125, '1153000000'),
  ('금천구', 37.4569, 126.8955, 58, 124, '1154500000'),
  ('노원구', 37.6542, 127.0568, 61, 129, '1135000000'),
  ('도봉구', 37.6688, 127.0471, 61, 129, '1132000000'),
  ('동대문구', 37.5744, 127.0396, 61, 127, '1123000000'),
  ('동작구', 37.5124, 126.9393, 59, 126, '1159000000'),
  ('마포구', 37.5663, 126.9019, 59, 127, '1144000000'),
  ('서대문구', 37.5791, 126.9368, 59, 127, '1141000000'),
  ('서초구', 37.4837, 127.0324, 61, 125, '1165000000'),
  ('성동구', 37.5634, 127.0369, 61, 127, '1120000000'),
  ('성북구', 37.5894, 127.0167, 60, 127, '1129000000'),
  ('송파구', 37.5145, 127.1059, 62, 126, '1171000000'),
  ('양천구', 37.517, 126.8665, 58, 126, '1147000000'),
  ('영등포구', 37.5264, 126.8962, 58, 126, '1156000000'),
  ('용산구', 37.5326, 126.9905, 60, 126, '1117000000'),
  ('은평구', 37.6027, 126.9291, 59, 127, '1138000000'),
  ('종로구', 37.5735, 126.979, 60, 127, '1111000000'),
  ('중구', 37.5641, 126.9979, 60, 127, '1114000000'),
  ('중랑구', 37.6066, 127.0927, 62, 128, '1126000000'),
  ('수원', 37.2636, 127.0286, 61, 120, '4111000000'),
  ('성남', 37.42, 127.1267, 62, 124, '4113000000'),
  ('고양', 37.6584, 126.832, 57, 129, '4128000000'),
  ('용인', 37.2411, 127.1776, 63, 120, '4146000000'),
  ('부천', 37.5034, 126.766, 56, 125, '4119000000'),
  ('하남', 37.5393, 127.2149, 64, 126, '4145000000'),
  ('인천', 37.4563, 126.7052, 55, 124, '2800000000'),
  ('부산', 35.1796, 129.0756, 98, 76, '2600000000'),
  ('대구', 35.8714, 128.6014, 89, 91, '2700000000'),
  ('광주', 35.1595, 126.8526, 58, 74, '2914000000'),
  ('대전', 36.3504, 127.3845, 67, 100, '3000000000'),
  ('울산', 35.5384, 129.3114, 102, 84, '3100000000'),
  ('세종', 36.48, 127.289, 66, 103, '3611000000'),
  ('제주', 33.4996, 126.5312, 53, 38, '5011000000')
on conflict (name) do update
  set lat = excluded.lat, lon = excluded.lon, nx = excluded.nx, ny = excluded.ny, area_no = excluded.area_no;

-- 수집 함수 호출용 비밀값(자동 생성, 한 번만).
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'nagado_collect_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'nagado_collect_secret');
  end if;
end $$;

-- 앱이 호출하는 유일한 함수: 오늘(한국시간) 하루치 조건을 JSON 으로.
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
    select h.ts, h.temp, h.pop, h.pty, h.wind, h.humidity,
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
                 'temp', h.temp, 'pop', h.pop, 'pty', h.pty, 'wind', h.wind,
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

-- (이미 만든 DB 용) 예비 측정소 칸
alter table public.regions add column if not exists station_alts text[];
