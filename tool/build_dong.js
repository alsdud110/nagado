// 행정동 경계 GeoJSON → 앱용 압축 JSON(assets/dong.json). 휴대폰 안에서 위치 → 행정동을 찾는 데 쓴다.
//
// 원자료: https://github.com/vuski/admdongkor  (verYYYYMMDD/HangJeongDong_verYYYYMMDD.geojson)
//   통계청 SGIS 행정동 경계(공공누리 1유형)를 가공한 것, CC BY 4.0. 앱 설정 > 데이터 출처에 표기를 유지할 것.
// 사용: node tool/build_dong.js <HangJeongDong.geojson> assets/dong.json 0.0005
//
// 출력 행: { c: 행정동코드(10자리), s: 시도, g: 시군구, n: 동, b: [minx,miny,maxx,maxy], m: [중심x,중심y], r: [고리...] }
//   좌표는 경도·위도 × 1e4 정수(약 11m). 고리는 [x0,y0, dx1,dy1, dx2,dy2, ...] 차분 부호화.
//   경계선은 Douglas-Peucker 로 tol(도 단위, 0.0005 ≈ 45m) 만큼 단순화한다.
const fs = require('fs');

const [inp, out, tolArg] = process.argv.slice(2);
if (!inp || !out) {
  console.error('usage: node tool/build_dong.js <in.geojson> <out.json> [tolDeg]');
  process.exit(1);
}
const tol = Number(tolArg || 0.0005);
const gj = JSON.parse(fs.readFileSync(inp, 'utf8'));

function dp(pts, eps) {
  if (pts.length < 3) return pts;
  const keep = new Uint8Array(pts.length);
  keep[0] = keep[pts.length - 1] = 1;
  const stack = [[0, pts.length - 1]];
  while (stack.length) {
    const [a, b] = stack.pop();
    const [ax, ay] = pts[a], [bx, by] = pts[b];
    const dx = bx - ax, dy = by - ay, len = Math.hypot(dx, dy) || 1e-12;
    let md = 0, mi = -1;
    for (let i = a + 1; i < b; i++) {
      const d = Math.abs(dy * pts[i][0] - dx * pts[i][1] + bx * ay - by * ax) / len;
      if (d > md) { md = d; mi = i; }
    }
    if (md > eps) { keep[mi] = 1; stack.push([a, mi], [mi, b]); }
  }
  return pts.filter((_, i) => keep[i]);
}

// 닫힌 고리는 시작=끝이라 기준선 길이가 0 → 시작점에서 가장 먼 점으로 둘로 나눠 단순화한다.
function simplifyRing(ring) {
  let far = 0, fd = -1;
  for (let i = 1; i < ring.length; i++) {
    const d = Math.hypot(ring[i][0] - ring[0][0], ring[i][1] - ring[0][1]);
    if (d > fd) { fd = d; far = i; }
  }
  const r = [...dp(ring.slice(0, far + 1), tol), ...dp(ring.slice(far), tol).slice(1)];
  return r.length >= 4 ? r : ring;
}

const S = 1e4;
const rows = [];
let points = 0;
for (const f of gj.features) {
  const g = f.geometry;
  const polys = g.type === 'Polygon' ? [g.coordinates] : g.coordinates;
  const rings = [];
  let minx = Infinity, miny = Infinity, maxx = -Infinity, maxy = -Infinity, cx = 0, cy = 0, cn = 0;
  for (const poly of polys) {
    for (const ring of poly) {
      const r = simplifyRing(ring);
      const enc = [];
      let px = 0, py = 0;
      r.forEach(([x, y], i) => {
        const ix = Math.round(x * S), iy = Math.round(y * S);
        if (i === 0) enc.push(ix, iy); else enc.push(ix - px, iy - py);
        px = ix; py = iy;
        minx = Math.min(minx, ix); miny = Math.min(miny, iy); maxx = Math.max(maxx, ix); maxy = Math.max(maxy, iy);
        cx += ix; cy += iy; cn++;
      });
      rings.push(enc);
      points += r.length;
    }
  }
  const p = f.properties;
  rows.push({
    c: p.adm_cd2, s: p.sidonm, g: p.sggnm, n: p.adm_nm.split(' ').slice(-1)[0],
    b: [minx, miny, maxx, maxy], m: [Math.round(cx / cn), Math.round(cy / cn)], r: rings,
  });
}
fs.writeFileSync(out, JSON.stringify(rows));
console.log('features', rows.length, 'points', points, 'bytes', fs.statSync(out).size);
