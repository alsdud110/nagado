import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 행정동 하나.
class Dong {
  const Dong({required this.code, required this.sido, required this.sgg, required this.name, required this.lat, required this.lon});

  /// 행정동 코드 10자리(앞 5자리가 시군구).
  final String code;
  final String sido;
  final String sgg;
  final String name;

  /// 동 경계의 중심점. 기기에는 실제 위치 대신 이 값만 남긴다.
  final double lat;
  final double lon;
}

class _Row {
  _Row(this.dong, this.minx, this.miny, this.maxx, this.maxy, this.rings);
  final Dong dong;
  final int minx, miny, maxx, maxy;
  final List<Int32List> rings;
}

/// 전국 행정동 경계(assets/dong.json, 만드는 법은 tool/build_dong.js).
/// 위치 → 행정동을 기기 안에서만 찾는다. 위치를 밖으로 보내지 않는다.
class DongIndex {
  DongIndex._(this._rows);
  final List<_Row> _rows;

  static const _scale = 1e4;

  /// 경계 밖(해안·섬 근처 바다 등)일 때 가장 가까운 동을 찾는 범위(도, 약 3km).
  static const _nearDeg = 0.03;

  static Future<DongIndex>? _loading;

  /// 처음 한 번만 읽는다(약 1.7MB).
  static Future<DongIndex> load([AssetBundle? bundle]) {
    final f = _loading ??= _load(bundle ?? rootBundle);
    // 실패하면 다음에 다시 읽도록 비워 둔다.
    f.catchError((Object _) {
      _loading = null;
      return DongIndex._(const []);
    });
    return f;
  }

  static Future<DongIndex> _load(AssetBundle bundle) async {
    final raw = await bundle.loadString('assets/dong.json');
    return DongIndex._(await compute(_parse, raw));
  }

  /// 테스트용: JSON 문자열에서 바로 만든다.
  @visibleForTesting
  factory DongIndex.fromJson(String raw) => DongIndex._(_parse(raw));

  static List<_Row> _parse(String raw) {
    final list = jsonDecode(raw) as List;
    return [
      for (final e in list.cast<Map<String, dynamic>>())
        () {
          final b = (e['b'] as List).cast<int>();
          final m = (e['m'] as List).cast<int>();
          return _Row(
            Dong(
              code: e['c'] as String,
              sido: e['s'] as String,
              sgg: e['g'] as String,
              name: e['n'] as String,
              lat: m[1] / _scale,
              lon: m[0] / _scale,
            ),
            b[0], b[1], b[2], b[3],
            [for (final r in (e['r'] as List)) _decodeRing((r as List).cast<int>())],
          );
        }(),
    ];
  }

  /// [x0,y0, dx1,dy1, ...] 차분 → 절대 좌표.
  static Int32List _decodeRing(List<int> d) {
    final out = Int32List(d.length);
    for (var i = 0; i < d.length; i++) {
      out[i] = i < 2 ? d[i] : out[i - 2] + d[i];
    }
    return out;
  }

  int get length => _rows.length;

  /// 전체 행정동(동네 고르기용).
  Iterable<Dong> get dongs => _rows.map((r) => r.dong);

  /// 위치가 들어 있는 행정동. 경계 바로 밖이면 3km 안에서 중심이 가장 가까운 동, 국외면 null.
  Dong? find(double lat, double lon) {
    final x = lon * _scale, y = lat * _scale;
    for (final r in _rows) {
      if (x < r.minx || x > r.maxx || y < r.miny || y > r.maxy) continue;
      if (_inside(r.rings, x, y)) return r.dong;
    }
    Dong? best;
    var bestD = double.infinity;
    for (final r in _rows) {
      final d = (r.dong.lat - lat) * (r.dong.lat - lat) + (r.dong.lon - lon) * (r.dong.lon - lon);
      if (d < bestD) {
        bestD = d;
        best = r.dong;
      }
    }
    return bestD <= _nearDeg * _nearDeg ? best : null;
  }

  /// 짝홀 규칙. 모든 고리를 함께 보므로 구멍(다른 동을 둘러싼 동)과 여러 조각(섬)도 맞게 처리된다.
  static bool _inside(List<Int32List> rings, double x, double y) {
    var inside = false;
    for (final r in rings) {
      final n = r.length ~/ 2;
      for (var i = 0, j = n - 1; i < n; j = i++) {
        final xi = r[2 * i].toDouble(), yi = r[2 * i + 1].toDouble();
        final xj = r[2 * j].toDouble(), yj = r[2 * j + 1].toDouble();
        if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
      }
    }
    return inside;
  }
}
