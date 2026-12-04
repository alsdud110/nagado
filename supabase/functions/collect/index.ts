// 나가도 돼? — 공공데이터 수집 함수 (Supabase Edge Function, 이름: collect)
//
// 두 가지로 불린다.
//   - 본문 {}              : pg_cron 이 매시간. 프리셋 동네(regions) 전부를 받는다.
//   - 본문 {spot:{nx,ny,area_no}} : spot_conditions(DB 함수)가 현재 위치 한 곳만 즉시 받게 할 때.
// 공공데이터 API 6종을 받아 DB 에 저장하고, 앱은 DB 만 읽는다.
// - 인증키: Edge Function Secret `DATA_GO_KR_KEY` (Decoding 키). 코드·로그·응답에 절대 남기지 않는다.
// - 호출 보호: 헤더 x-collect-secret 이 Vault 의 nagado_collect_secret 과 같아야 실행한다.
// - API 하나가 실패해도 나머지는 계속 수집한다. 결과 요약은 collect_runs 테이블에 남긴다.
//
// 대시보드에서 배포할 때 "Verify JWT" 는 끈다(위 비밀값 헤더로 대신 막는다).

import postgres from 'npm:postgres@3.4.5';

const KEY = Deno.env.get('DATA_GO_KR_KEY') ?? '';
const sql = postgres(Deno.env.get('SUPABASE_DB_URL')!, { prepare: false, max: 4 });

const KMA = 'https://apis.data.go.kr/1360000/VilageFcstInfoService_2.0';
const AIR = 'https://apis.data.go.kr/B552584/ArpltnInforInqireSvc';
const STN = 'https://apis.data.go.kr/B552584/MsrstnInfoInqireSvc';
const UV = 'https://apis.data.go.kr/1360000/LivingWthrIdxServiceV5';
const POLLEN = 'https://apis.data.go.kr/1360000/HealthWthrIdxServiceV3';
const SUN = 'https://apis.data.go.kr/B090041/openapi/service/RiseSetInfoService';

// 버전마다 오퍼레이션 이름이 바뀌어 온 API 는 후보를 차례로 시도한다.
const UV_OPS = ['getUVIdxV5', 'getUVIdxV4'];
const POLLEN_OPS = {
  pine: ['getPinePollenRiskIdxV3'],
  oak: ['getOakPollenRiskIdxV3'],
  weeds: ['getWeedsPollenRiskndxV3', 'getWeedsPollenRiskIdxV3'],
} as const;

type Region = {
  name: string; lat: number; lon: number; nx: number; ny: number; area_no: string;
  station_name: string | null;
  station_alts: string[] | null; // 가까운 순 예비 측정소(주 측정소가 점검 중일 때)
};

// ───────── 시간(한국시간) ─────────
const pad = (n: number, l = 2) => String(n).padStart(l, '0');
/** 한국시간 기준 날짜·시각 성분. */
function kst(offsetHours = 0) {
  const d = new Date(Date.now() + (9 + offsetHours) * 3600_000);
  return { y: d.getUTCFullYear(), m: d.getUTCMonth() + 1, d: d.getUTCDate(), h: d.getUTCHours(), min: d.getUTCMinutes() };
}
const ymd = (t: { y: number; m: number; d: number }) => `${t.y}${pad(t.m)}${pad(t.d)}`;
const isoDay = (s: string) => `${s.slice(0, 4)}-${s.slice(4, 6)}-${s.slice(6, 8)}`;
/** YYYYMMDD + 시(0~) → timestamptz 문자열(+09:00). 시가 24 이상이면 다음 날로 넘긴다. */
function kstTs(day: string, hour: number): string {
  const base = Date.UTC(+day.slice(0, 4), +day.slice(4, 6) - 1, +day.slice(6, 8), hour) - 9 * 3600_000;
  return new Date(base).toISOString();
}

// ───────── 호출 공통 ─────────
const mask = (s: string) => (KEY ? s.split(KEY).join('***').split(encodeURIComponent(KEY)).join('***') : s);

async function call(base: string, op: string, params: Record<string, string | number>, json = true): Promise<string> {
  const u = new URL(`${base}/${op}`);
  u.searchParams.set('serviceKey', KEY);
  for (const [k, v] of Object.entries(params)) u.searchParams.set(k, String(v));
  const r = await fetch(u, { signal: AbortSignal.timeout(20_000) });
  const text = await r.text();
  if (!r.ok) throw new Error(`${op} HTTP ${r.status}: ${mask(text.slice(0, 160))}`);
  if (json && !text.trimStart().startsWith('{')) throw new Error(`${op} not JSON: ${mask(text.slice(0, 160))}`);
  return text;
}

/** JSON 응답에서 item 배열을 꺼낸다. resultCode 가 00 이 아니면 오류. */
async function items(base: string, op: string, params: Record<string, string | number>): Promise<any[]> {
  return (await page(base, op, params)).list;
}

/** items + 전체 개수(totalCount). 여러 페이지를 받아야 하는 목록용. */
async function page(base: string, op: string, params: Record<string, string | number>): Promise<{ list: any[]; total: number }> {
  const j = JSON.parse(await call(base, op, params));
  const header = j?.response?.header;
  if (header && header.resultCode !== '00') throw new Error(`${op} ${header.resultCode} ${header.resultMsg}`);
  const body = j?.response?.body;
  const it = body?.items;
  const arr = Array.isArray(it) ? it : it?.item;
  const list = arr == null || arr === '' ? [] : Array.isArray(arr) ? arr : [arr];
  return { list, total: Number(body?.totalCount ?? list.length) };
}

/** 후보 오퍼레이션을 차례로 시도. 모두 실패하면 각각의 실패 이유를 함께 남긴다. */
async function firstOk<T>(ops: readonly string[], fn: (op: string) => Promise<T>): Promise<T> {
  const reasons: string[] = [];
  for (const op of ops) {
    try { return await fn(op); } catch (e) { reasons.push((e instanceof Error ? e.message : String(e)).slice(0, 200)); }
  }
  throw new Error(reasons.join(' | '));
}

/** 동시에 n개씩 실행. */
async function pool<T>(list: T[], n: number, fn: (x: T) => Promise<void>) {
  let i = 0;
  await Promise.all(Array.from({ length: Math.min(n, list.length) }, async () => {
    while (i < list.length) await fn(list[i++]);
  }));
}

const num = (v: unknown): number | null => {
  if (v == null) return null;
  const n = parseFloat(String(v));
  return Number.isFinite(n) ? n : null;
};

// ───────── 1. 기상청 단기예보 + 초단기실황 ─────────
const FCST_BASES = [2, 5, 8, 11, 14, 17, 20, 23];

/** 지금 받을 수 있는 가장 최근 단기예보 발표(발표 후 약 10분 뒤 제공). */
function latestFcstBase(): { day: string; time: string } {
  const t = kst(-0.25); // 15분 여유
  const h = [...FCST_BASES].reverse().find((b) => b <= t.h);
  if (h != null) return { day: ymd(t), time: `${pad(h)}00` };
  return { day: ymd(kst(-24)), time: '2300' };
}

function pcpMm(v: string): number | null {
  if (!v || v.includes('없음')) return 0;
  if (v.includes('미만')) return 0.5;
  return num(v.replace(/[^0-9.]/g, ' ').trim().split(/\s+/)[0]);
}

async function collectForecast(nx: number, ny: number, base: { day: string; time: string }) {
  const list = await items(KMA, 'getVilageFcst', {
    pageNo: 1, numOfRows: 1000, dataType: 'JSON', base_date: base.day, base_time: base.time, nx, ny,
  });
  const byTs = new Map<string, Record<string, number | null>>();
  for (const it of list) {
    const hour = parseInt(String(it.fcstTime).slice(0, 2), 10);
    const ts = kstTs(String(it.fcstDate), hour);
    const row = byTs.get(ts) ?? {};
    const v = String(it.fcstValue);
    switch (it.category) {
      case 'TMP': row.temp = num(v); break;
      case 'POP': row.pop = num(v); break;
      case 'PTY': row.pty = num(v); break;
      case 'PCP': row.pcp = pcpMm(v); break;
      case 'WSD': row.wind = num(v); break;
      case 'REH': row.hum = num(v); break;
    }
    byTs.set(ts, row);
  }
  const rows = [...byTs.entries()].map(([ts, r]) => ({
    nx, ny, ts, temp: r.temp ?? null, pop: r.pop ?? null, pty: r.pty ?? null,
    pcp_mm: r.pcp ?? null, wind: r.wind ?? null, humidity: r.hum ?? null,
  }));
  if (rows.length === 0) throw new Error(`getVilageFcst empty ${nx},${ny} ${base.day}${base.time} (${list.length} items)`);
  await sql`
    insert into hourly ${sql(rows, 'nx', 'ny', 'ts', 'temp', 'pop', 'pty', 'pcp_mm', 'wind', 'humidity')}
    on conflict (nx, ny, ts) do update set
      temp = excluded.temp, pop = excluded.pop, pty = excluded.pty, pcp_mm = excluded.pcp_mm,
      wind = excluded.wind, humidity = excluded.humidity, updated_at = now()
    where hourly.observed = false`;
  return rows.length;
}

/** 지금 시각 실측값(초단기실황, 매시 40분 이후 제공)으로 현재 시간 칸을 채운다. 강수확률은 예보값 유지. */
async function collectNow(nx: number, ny: number) {
  const t = kst(-0.75);
  const day = ymd(t), time = `${pad(t.h)}00`;
  const list = await items(KMA, 'getUltraSrtNcst', {
    pageNo: 1, numOfRows: 20, dataType: 'JSON', base_date: day, base_time: time, nx, ny,
  });
  const v: Record<string, number | null> = {};
  for (const it of list) v[it.category] = num(it.obsrValue);
  if (v.T1H == null) throw new Error(`getUltraSrtNcst empty ${nx},${ny} ${day}${time} (${list.length} items)`);
  const ts = kstTs(day, t.h);
  await sql`
    insert into hourly (nx, ny, ts, temp, pty, pcp_mm, wind, humidity, observed)
    values (${nx}, ${ny}, ${ts}, ${v.T1H}, ${v.PTY ?? null}, ${v.RN1 ?? null}, ${v.WSD ?? null}, ${v.REH ?? null}, true)
    on conflict (nx, ny, ts) do update set
      temp = excluded.temp, pty = excluded.pty, pcp_mm = excluded.pcp_mm, wind = excluded.wind,
      humidity = excluded.humidity, observed = true, updated_at = now()`;
  return 1;
}

// ───────── 2. 에어코리아 ─────────
type Station = { name: string; lat: number; lon: number };

/** 도시대기 측정소 목록. stations 테이블에 저장해 두고 7일이 지나면 다시 받는다(측정소 목록의 dmX/dmY = WGS84). */
async function loadStations(): Promise<Station[]> {
  const cached = await sql<(Station & { fresh: boolean })[]>`
    select name, lat, lon, updated_at > now() - interval '7 days' as fresh from stations`;
  if (cached.length > 0 && cached.every((s) => s.fresh)) return cached;
  // 한 번에 주는 개수가 요청보다 적을 수 있어서 totalCount 를 채울 때까지 페이지를 넘긴다.
  const all: any[] = [];
  for (let p = 1; p <= 20; p++) {
    const { list, total } = await page(STN, 'getMsrstnList', { returnType: 'json', numOfRows: 500, pageNo: p });
    all.push(...list);
    if (list.length === 0 || all.length >= total) break;
  }
  const stations = [...new Map(all
    // 도시대기 측정소 중 미세먼지(PM10)를 실제로 재는 곳만.
    .filter((s) => (!s.mangName || String(s.mangName).includes('도시대기')) && (!s.item || String(s.item).includes('PM10')))
    .map((s) => {
      const a = num(s.dmX), b = num(s.dmY);
      if (a == null || b == null) return null;
      // 필드 이름과 상관없이 범위로 위도·경도를 가린다(한국: 위도 33~39, 경도 124~132).
      const [lat, lon] = a < 90 && b > 90 ? [a, b] : [b, a];
      return { name: String(s.stationName), lat, lon };
    })
    .filter((s): s is Station => s != null)
    // 이름이 같은 측정소가 목록에 두 번 나올 수 있어 중복을 뺀다.
    .map((s) => [s.name, s] as const)).values()];
  if (stations.length === 0) {
    if (cached.length > 0) return cached; // 목록 API 가 실패하면 예전 목록이라도 쓴다
    throw new Error('getMsrstnList: no stations');
  }
  await sql`
    insert into stations ${sql(stations, 'name', 'lat', 'lon')}
    on conflict (name) do update set lat = excluded.lat, lon = excluded.lon, updated_at = now()`;
  return stations;
}

/** 가까운 순 측정소 4곳(주 1 + 예비 3). */
function nearestStations(stations: Station[], lat: number, lon: number): string[] {
  const dist = (s: Station) => {
    const dLat = s.lat - lat, dLon = (s.lon - lon) * Math.cos((lat * Math.PI) / 180);
    return dLat * dLat + dLon * dLon;
  };
  return [...stations].sort((a, b) => dist(a) - dist(b)).slice(0, 4).map((s) => s.name);
}

/** 측정소가 비어 있는 동네에 가장 가까운 도시대기 측정소를 채운다. */
async function assignStations(regions: Region[]) {
  const missing = regions.filter((r) => !r.station_name || !r.station_alts?.length);
  if (missing.length === 0) return 0;
  const stations = await loadStations();
  for (const r of missing) {
    const [main, ...alts] = nearestStations(stations, r.lat, r.lon);
    await sql`update regions set station_name = ${main}, station_alts = ${alts} where name = ${r.name}`;
    r.station_name = main;
    r.station_alts = alts;
  }
  return missing.length;
}

/** 주 측정소 값이 비어 있으면 예비 측정소를 가까운 순으로 시도한다. 저장은 주 측정소 이름으로 한다. */
async function collectAir(station: string, alts: string[]) {
  const tried: string[] = [];
  for (const candidate of [station, ...alts]) {
    const list = await items(AIR, 'getMsrstnAcctoRltmMesureDnsty', {
      returnType: 'json', numOfRows: 3, pageNo: 1, stationName: candidate, dataTerm: 'DAILY', ver: '1.0',
    });
    // 최신 칸이 점검 중('-')이면 바로 이전 값을 쓴다.
    const pm10Row = list.find((x) => num(x.pm10Value) != null);
    const pm25Row = list.find((x) => num(x.pm25Value) != null);
    if (!pm10Row && !pm25Row) {
      tried.push(`${candidate}(${list.length})`);
      continue;
    }
    await saveAir(station, pm10Row, pm25Row);
    return 1;
  }
  throw new Error(`air empty ${tried.join(', ')}`);
}

async function saveAir(station: string, pm10Row: any, pm25Row: any) {
  await sql`
    insert into air_now (station_name, data_time, pm10, pm25)
    values (${station}, ${(pm10Row ?? pm25Row).dataTime ?? null},
            ${pm10Row ? Math.round(num(pm10Row.pm10Value)!) : null},
            ${pm25Row ? Math.round(num(pm25Row.pm25Value)!) : null})
    on conflict (station_name) do update set
      data_time = excluded.data_time, pm10 = excluded.pm10, pm25 = excluded.pm25, updated_at = now()`;
  return 1;
}

// ───────── 3. 자외선 · 꽃가루 (06시·18시 발표) ─────────
function latestIdxBase(): { day: string; hour: number; time: string } {
  const t = kst(-0.5);
  if (t.h >= 18) return { day: ymd(t), hour: 18, time: `${ymd(t)}18` };
  if (t.h >= 6) return { day: ymd(t), hour: 6, time: `${ymd(t)}06` };
  const y = ymd(kst(-24.5));
  return { day: y, hour: 18, time: `${y}18` };
}

/** 시군구 코드 → 같은 시 → 시도 순서의 상위 코드(일반구·결과 없는 코드 대비). 예: 4111100000 → 4111000000 → 4100000000 */
function areaFallbacks(areaNo: string): string[] {
  return [...new Set([areaNo, `${areaNo.slice(0, 4)}000000`, `${areaNo.slice(0, 2)}00000000`])];
}

async function collectUv(areaNo: string, base: { day: string; hour: number; time: string }) {
  let it: any = null;
  for (const code of areaFallbacks(areaNo)) {
    try {
      const list = await firstOk(UV_OPS, (op) => items(UV, op, { pageNo: 1, numOfRows: 10, dataType: 'JSON', areaNo: code, time: base.time }));
      it = list[0];
    } catch (e) {
      // 'NO_DATA'(검색결과 없음)면 상위 코드로, 그 밖의 오류는 그대로 올린다.
      if (!/\b03\b|NO_DATA|검색결과/.test(String(e instanceof Error ? e.message : e))) throw e;
    }
    if (it) break;
  }
  if (!it) return 0;
  const rows: { area_no: string; ts: string; uv: number }[] = [];
  for (let k = 0; k <= 75; k += 3) {
    const v = num(it[`h${k}`]);
    if (v == null) continue;
    for (let j = 0; j < 3; j++) rows.push({ area_no: areaNo, ts: kstTs(base.day, base.hour + k + j), uv: Math.round(v) });
  }
  if (rows.length === 0) return 0;
  await sql`
    insert into uv_hourly ${sql(rows, 'area_no', 'ts', 'uv')}
    on conflict (area_no, ts) do update set uv = excluded.uv, updated_at = now()`;
  return rows.length;
}

async function collectPollen(areaNo: string, base: { day: string; hour: number; time: string }, month: number) {
  const kinds = ([
    ['pine', month >= 3 && month <= 6],
    ['oak', month >= 3 && month <= 6],
    ['weeds', month >= 8 && month <= 10],
  ] as const).filter(([, on]) => on).map(([k]) => k);
  if (kinds.length === 0) return 0;
  // today/tomorrow/dayaftertomorrow 를 발표일 기준 날짜로 바꿔 저장.
  const dayKeys = ['today', 'tomorrow', 'dayaftertomorrow', 'twodaysaftertomorrow'];
  const byDay = new Map<string, Record<string, number | null>>();
  for (const kind of kinds) {
    const list = await firstOk(POLLEN_OPS[kind], (op) =>
      items(POLLEN, op, { pageNo: 1, numOfRows: 10, dataType: 'JSON', areaNo, time: base.time }));
    const it = list[0];
    if (!it) continue;
    dayKeys.forEach((k, i) => {
      const v = num(it[k]);
      if (v == null) return;
      const day = new Date(Date.UTC(+base.day.slice(0, 4), +base.day.slice(4, 6) - 1, +base.day.slice(6, 8) + i)).toISOString().slice(0, 10);
      const row = byDay.get(day) ?? {};
      row[kind] = v;
      byDay.set(day, row);
    });
  }
  for (const [day, r] of byDay) {
    await sql`
      insert into pollen_daily (area_no, day, pine, oak, weeds)
      values (${areaNo}, ${day}, ${r.pine ?? null}, ${r.oak ?? null}, ${r.weeds ?? null})
      on conflict (area_no, day) do update set
        pine = coalesce(excluded.pine, pollen_daily.pine), oak = coalesce(excluded.oak, pollen_daily.oak),
        weeds = coalesce(excluded.weeds, pollen_daily.weeds), updated_at = now()`;
  }
  return byDay.size;
}

// ───────── 4. 일출·일몰 (XML 전용, 하루 한 번) ─────────
async function fetchSun(lat: number, lon: number, day: string): Promise<{ sunrise: string | null; sunset: string }> {
  const xml = await call(SUN, 'getLCRiseSetInfo', {
    locdate: day, longitude: lon.toFixed(4), latitude: lat.toFixed(4), dnYn: 'Y',
  }, false);
  const tag = (name: string) => xml.match(new RegExp(`<${name}>\\s*([^<]*?)\\s*</${name}>`))?.[1] ?? null;
  const code = tag('resultCode');
  if (code !== '00') throw new Error(`getLCRiseSetInfo ${code ?? tag('returnAuthMsg')} ${tag('resultMsg') ?? ''}`);
  const sunset = tag('sunset');
  if (!sunset) throw new Error(`sun empty ${lat.toFixed(2)},${lon.toFixed(2)}: ${mask(xml.replace(/\s+/g, ' ').slice(0, 200))}`);
  return { sunrise: tag('sunrise'), sunset };
}

async function collectSun(r: Region, day: string) {
  const { sunrise, sunset } = await fetchSun(r.lat, r.lon, day);
  await sql`
    insert into sun_daily (region, day, sunrise, sunset)
    values (${r.name}, ${isoDay(day)}, ${sunrise}, ${sunset})
    on conflict (region, day) do update set sunrise = excluded.sunrise, sunset = excluded.sunset, updated_at = now()`;
  return 1;
}

// ───────── 5. 현재 위치 한 곳(spot) ─────────
/** 기상청 격자(nx, ny) → 격자 중심 위경도. lib/data/places.dart kmaGrid 의 역변환. */
function gridToLatLon(nx: number, ny: number): { lat: number; lon: number } {
  const re = 6371.00877 / 5.0, deg = Math.PI / 180;
  const slat1 = 30 * deg, slat2 = 60 * deg, olon = 126 * deg, olat = 38 * deg, xo = 43, yo = 136;
  let sn = Math.tan(Math.PI * 0.25 + slat2 * 0.5) / Math.tan(Math.PI * 0.25 + slat1 * 0.5);
  sn = Math.log(Math.cos(slat1) / Math.cos(slat2)) / Math.log(sn);
  let sf = Math.tan(Math.PI * 0.25 + slat1 * 0.5);
  sf = Math.pow(sf, sn) * Math.cos(slat1) / sn;
  let ro = Math.tan(Math.PI * 0.25 + olat * 0.5);
  ro = re * sf / Math.pow(ro, sn);
  const xn = nx - xo, yn = ro - (ny - yo);
  let ra = Math.sqrt(xn * xn + yn * yn);
  if (sn < 0) ra = -ra;
  const alat = 2 * Math.atan(Math.pow((re * sf) / ra, 1 / sn)) - Math.PI * 0.5;
  let theta: number;
  if (Math.abs(xn) <= 0) theta = 0;
  else if (Math.abs(yn) <= 0) theta = (xn < 0 ? -1 : 1) * Math.PI * 0.5;
  else theta = Math.atan2(xn, yn);
  return { lat: alat / deg, lon: (theta / sn + olon) / deg };
}

type Spot = { nx: number; ny: number; area_no: string; lat: number | null; lon: number | null; station_name: string | null; station_alts: string[] | null };

async function runSpot(input: unknown) {
  const p = input as Record<string, unknown>;
  const nx = Number(p?.nx), ny = Number(p?.ny), areaNo = String(p?.area_no ?? '');
  if (!Number.isInteger(nx) || !Number.isInteger(ny) || !/^\d{10}$/.test(areaNo)) throw new Error('bad spot');
  // spot_conditions 가 검증하고 등록한 곳만 받는다.
  const [spot] = await sql<Spot[]>`
    select nx, ny, area_no, lat, lon, station_name, station_alts from spots
    where nx = ${nx} and ny = ${ny} and area_no = ${areaNo}`;
  if (!spot) throw new Error('unknown spot');

  const counts: Record<string, number> = {};
  const errors: Record<string, string> = {};
  const track = async (source: string, fn: () => Promise<number>) => {
    try { counts[source] = await fn(); } catch (e) { errors[source] = mask(e instanceof Error ? e.message : String(e)).slice(0, 300); }
  };

  if (spot.lat == null || spot.lon == null) {
    const c = gridToLatLon(nx, ny);
    spot.lat = c.lat; spot.lon = c.lon;
    await sql`update spots set lat = ${c.lat}, lon = ${c.lon} where nx = ${nx} and ny = ${ny} and area_no = ${areaNo}`;
  }
  const today = ymd(kst());

  // 날씨: 1시간 안에 받은 값이 있으면(다른 요청·프리셋 동네와 같은 격자) 건너뛴다.
  const [{ fresh, has_early }] = await sql`
    select coalesce(max(updated_at) > now() - interval '60 minutes', false) as fresh,
           exists(select 1 from hourly where nx = ${nx} and ny = ${ny} and ts = ${kstTs(today, 3)}) as has_early
    from hourly where nx = ${nx} and ny = ${ny}`;
  if (!fresh) {
    const fcstBase = latestFcstBase();
    if (!has_early && fcstBase.time !== '0200' && kst().h >= 3) {
      await track('forecast_early', () => collectForecast(nx, ny, { day: today, time: '0200' }));
    }
    await track('forecast', () => collectForecast(nx, ny, fcstBase));
    await track('now', () => collectNow(nx, ny));
  }

  // 미세먼지: 가까운 측정소를 정하고, 50분 안에 받은 값이 없을 때만.
  await track('air', async () => {
    if (!spot.station_name) {
      const [main, ...alts] = nearestStations(await loadStations(), spot.lat!, spot.lon!);
      await sql`update spots set station_name = ${main}, station_alts = ${alts} where nx = ${nx} and ny = ${ny} and area_no = ${areaNo}`;
      spot.station_name = main; spot.station_alts = alts;
    }
    const [{ air_fresh }] = await sql`
      select exists(select 1 from air_now where station_name = ${spot.station_name} and updated_at > now() - interval '50 minutes') as air_fresh`;
    return air_fresh ? 0 : collectAir(spot.station_name!, spot.station_alts ?? []);
  });

  // 자외선·꽃가루: 시군구별, 이번 발표분이 없을 때만.
  const idxBase = latestIdxBase();
  const since = kstTs(idxBase.day, idxBase.hour);
  const [{ uv_fresh, pollen_fresh }] = await sql`
    select exists(select 1 from uv_hourly where area_no = ${areaNo} and updated_at >= ${since}) as uv_fresh,
           exists(select 1 from pollen_daily where area_no = ${areaNo} and updated_at >= ${since}) as pollen_fresh`;
  if (!uv_fresh) await track('uv', () => collectUv(areaNo, idxBase));
  if (!pollen_fresh) await track('pollen', () => collectPollen(areaNo, idxBase, kst().m));

  // 일출·일몰: 격자별 하루 한 번.
  const [{ sun_done }] = await sql`
    select exists(select 1 from sun_grid where nx = ${nx} and ny = ${ny} and day = ${isoDay(today)}) as sun_done`;
  if (!sun_done) {
    await track('sun', async () => {
      const { sunrise, sunset } = await fetchSun(spot.lat!, spot.lon!, today);
      await sql`
        insert into sun_grid (nx, ny, day, sunrise, sunset) values (${nx}, ${ny}, ${isoDay(today)}, ${sunrise}, ${sunset})
        on conflict (nx, ny, day) do update set sunrise = excluded.sunrise, sunset = excluded.sunset, updated_at = now()`;
      return 1;
    });
  }

  const ok = Object.keys(errors).length === 0;
  // 기록에는 격자·시군구만 남긴다(동·좌표는 서버에 오지도 않는다).
  const summary = { spot: { nx, ny, area_no: areaNo }, counts, errors };
  await sql`insert into collect_runs (ok, summary) values (${ok}, ${sql.json(summary)})`;
  return { ok, ...summary };
}

// ───────── 실행 ─────────
async function authorized(req: Request): Promise<boolean> {
  const given = req.headers.get('x-collect-secret') ?? '';
  if (given.length < 32) return false;
  const [row] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'nagado_collect_secret'`;
  const expected: string = row?.decrypted_secret ?? '';
  if (expected.length !== given.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ given.charCodeAt(i);
  return diff === 0;
}

async function run() {
  const counts: Record<string, number> = {};
  const errors: Record<string, string[]> = {};
  const failed: Record<string, number> = {};
  const track = async (source: string, fn: () => Promise<number>) => {
    try {
      const n = await fn(); // await 뒤에 읽어야 동시 실행끼리 값을 덮어쓰지 않는다
      counts[source] = (counts[source] ?? 0) + n;
    } catch (e) {
      failed[source] = (failed[source] ?? 0) + 1;
      const msg = mask(e instanceof Error ? e.message : String(e));
      (errors[source] ??= []).length < 3 && errors[source].push(msg);
    }
  };

  const regions = await sql<Region[]>`select name, lat, lon, nx, ny, area_no, station_name, station_alts from regions`;
  const today = ymd(kst());
  const month = kst().m;

  // 격자 중복 제거
  const grids = [...new Map(regions.map((r) => [`${r.nx},${r.ny}`, [r.nx, r.ny] as const])).values()];
  const fcstBase = latestFcstBase();
  const [{ has_early }] = await sql`
    select exists(select 1 from hourly where ts = ${kstTs(today, 3)}) as has_early`;

  await pool(grids, 3, async ([nx, ny]) => {
    // 오늘 이른 시간대가 비어 있으면(첫 실행 등) 02시 발표분으로 먼저 채운다.
    if (!has_early && fcstBase.time !== '0200' && kst().h >= 3) {
      await track('forecast', () => collectForecast(nx, ny, { day: today, time: '0200' }));
    }
    await track('forecast', () => collectForecast(nx, ny, fcstBase));
    await track('now', () => collectNow(nx, ny));
  });

  await track('stations', () => assignStations(regions));
  // 주 측정소별로 한 번씩(예비 목록은 처음 나온 동네 것).
  const airJobs = [...new Map(regions.filter((r) => r.station_name).map((r) => [r.station_name!, r.station_alts ?? []] as const)).entries()];
  await pool(airJobs, 3, ([s, alts]) => track('air', () => collectAir(s, alts)));

  const idxBase = latestIdxBase();
  const areas = [...new Set(regions.map((r) => r.area_no))];
  const [{ uv_fresh }] = await sql`
    select exists(select 1 from uv_hourly where updated_at >= ${kstTs(idxBase.day, idxBase.hour)}) as uv_fresh`;
  if (!uv_fresh) await pool(areas, 3, (a) => track('uv', () => collectUv(a, idxBase)));

  const [{ pollen_fresh }] = await sql`
    select exists(select 1 from pollen_daily where updated_at >= ${kstTs(idxBase.day, idxBase.hour)}) as pollen_fresh`;
  if (!pollen_fresh) await pool(areas, 3, (a) => track('pollen', () => collectPollen(a, idxBase, month)));

  const sunDone = new Set((await sql`select region from sun_daily where day = ${isoDay(today)}`).map((r) => r.region as string));
  await pool(regions.filter((r) => !sunDone.has(r.name)), 3, (r) => track('sun', () => collectSun(r, today)));

  // 오래된 값 정리
  await sql`delete from hourly where ts < now() - interval '3 days'`;
  await sql`delete from uv_hourly where ts < now() - interval '3 days'`;
  await sql`delete from pollen_daily where day < current_date - 3`;
  await sql`delete from sun_daily where day < current_date - 3`;
  await sql`delete from sun_grid where day < current_date - 3`;
  await sql`delete from spots where last_seen_at < now() - interval '30 days'`;
  await sql`delete from collect_runs where ran_at < now() - interval '14 days'`;

  const ok = Object.keys(errors).length === 0;
  const summary = { counts, failed, errors, fcstBase, idxBase: idxBase.time };
  await sql`insert into collect_runs (ok, summary) values (${ok}, ${sql.json(summary)})`;
  return { ok, ...summary };
}

Deno.serve(async (req) => {
  try {
    if (req.method !== 'POST' || !(await authorized(req))) {
      return new Response(JSON.stringify({ error: 'unauthorized' }), { status: 401, headers: { 'Content-Type': 'application/json' } });
    }
    if (!KEY) return new Response(JSON.stringify({ error: 'missing DATA_GO_KR_KEY' }), { status: 500 });
    const body = await req.json().catch(() => ({}));
    const result = body?.spot ? await runSpot(body.spot) : await run();
    return new Response(JSON.stringify(result), { headers: { 'Content-Type': 'application/json' } });
  } catch (e) {
    console.error('collect failed:', mask(e instanceof Error ? e.stack ?? e.message : String(e)));
    return new Response(JSON.stringify({ error: 'collect failed' }), { status: 500, headers: { 'Content-Type': 'application/json' } });
  }
});
