// assets/dong.json → supabase/migrations/0004_areas.sql (시군구 목록 + 기상청 격자 범위).
// 서버 spot_conditions 가 "이 시군구 코드가 진짜 있는지, 격자가 그 시군구 안인지"를 확인하는 데 쓴다.
// 사용: node tool/build_areas_sql.js assets/dong.json supabase/migrations/0004_areas.sql
const fs = require('fs');

const [inp, out] = process.argv.slice(2);
if (!inp || !out) {
  console.error('usage: node tool/build_areas_sql.js <dong.json> <out.sql>');
  process.exit(1);
}

// lib/data/places.dart kmaGrid 와 같은 식(기상청 LCC).
function kmaGrid(lat, lon) {
  const re = 6371.00877 / 5.0, deg = Math.PI / 180;
  const slat1 = 30 * deg, slat2 = 60 * deg, olon = 126 * deg, olat = 38 * deg, xo = 43, yo = 136;
  let sn = Math.tan(Math.PI * 0.25 + slat2 * 0.5) / Math.tan(Math.PI * 0.25 + slat1 * 0.5);
  sn = Math.log(Math.cos(slat1) / Math.cos(slat2)) / Math.log(sn);
  let sf = Math.tan(Math.PI * 0.25 + slat1 * 0.5);
  sf = Math.pow(sf, sn) * Math.cos(slat1) / sn;
  let ro = Math.tan(Math.PI * 0.25 + olat * 0.5);
  ro = re * sf / Math.pow(ro, sn);
  let ra = Math.tan(Math.PI * 0.25 + lat * deg * 0.5);
  ra = re * sf / Math.pow(ra, sn);
  let theta = lon * deg - olon;
  if (theta > Math.PI) theta -= 2 * Math.PI;
  if (theta < -Math.PI) theta += 2 * Math.PI;
  theta *= sn;
  return [Math.floor(ra * Math.sin(theta) + xo + 0.5), Math.floor(ro - ra * Math.cos(theta) + yo + 0.5)];
}

const rows = JSON.parse(fs.readFileSync(inp, 'utf8'));
const areas = new Map();
for (const r of rows) {
  const areaNo = r.c.slice(0, 5) + '00000';
  const a = areas.get(areaNo) ?? { sido: r.s, sgg: r.g, nx0: 1e9, nx1: -1e9, ny0: 1e9, ny1: -1e9 };
  const [minx, miny, maxx, maxy] = r.b.map((v) => v / 1e4);
  for (const [lon, lat] of [[minx, miny], [minx, maxy], [maxx, miny], [maxx, maxy]]) {
    const [nx, ny] = kmaGrid(lat, lon);
    a.nx0 = Math.min(a.nx0, nx); a.nx1 = Math.max(a.nx1, nx);
    a.ny0 = Math.min(a.ny0, ny); a.ny1 = Math.max(a.ny1, ny);
  }
  areas.set(areaNo, a);
}

const q = (s) => `'${String(s).replace(/'/g, "''")}'`;
const values = [...areas.entries()]
  .sort(([a], [b]) => a.localeCompare(b))
  .map(([no, a]) => `  (${q(no)}, ${q(a.sido)}, ${q(a.sgg)}, ${a.nx0}, ${a.nx1}, ${a.ny0}, ${a.ny1})`)
  .join(',\n');

fs.writeFileSync(out, `-- 나가도 돼? — 시군구 목록 + 기상청 격자 범위(자동 생성: node tool/build_areas_sql.js).
-- 0003_spots.sql 다음에 SQL Editor 에서 실행. 여러 번 실행해도 안전하다.
-- 원자료: 통계청 SGIS 행정동 경계(공공누리 1유형) 가공 vuski/admdongkor, CC BY 4.0

insert into public.areas (area_no, sido, sgg, nx_min, nx_max, ny_min, ny_max) values
${values}
on conflict (area_no) do update set
  sido = excluded.sido, sgg = excluded.sgg,
  nx_min = excluded.nx_min, nx_max = excluded.nx_max, ny_min = excluded.ny_min, ny_max = excluded.ny_max;
`);
console.log('areas', areas.size);
