import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/dong.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/data/repository.dart';

void main() {
  late DongIndex index;
  setUpAll(() => index = DongIndex.fromJson(File('assets/dong.json').readAsStringSync()));

  test('전국 행정동을 모두 읽는다', () => expect(index.length, greaterThan(3500)));

  test('위치 → 행정동', () {
    final cityHall = index.find(37.5663, 126.9779)!; // 서울시청
    expect((cityHall.sgg, cityHall.name), ('중구', '명동'), reason: '시청 본관(태평로1가)은 행정동 명동');

    final gangnam = index.find(37.4979, 127.0276)!; // 강남역
    expect(gangnam.sgg, anyOf('강남구', '서초구'), reason: '강남역은 두 구 경계');

    final gangneung = index.find(37.7640, 128.8996)!; // 강릉역
    expect(gangneung.sgg, '강릉시', reason: '프리셋에 없는 지역도 동까지 찾는다');

    final jeju = index.find(33.5104, 126.4914)!; // 제주공항
    expect(jeju.sido, '제주특별자치도');
  });

  test('바다 한가운데·국외는 null', () {
    expect(index.find(34.0, 124.0), isNull);
    expect(index.find(35.6762, 139.6503), isNull); // 도쿄
  });

  test('저장되는 현재 위치는 동 이름·코드·동 중심점뿐', () {
    final d = index.find(37.5663, 126.9779)!;
    final p = Place(d.name, d.lat, d.lon, isCurrent: true, code: d.code, area: '${d.sido} ${d.sgg}');
    expect(Place.fromJson(p.toJson()).code, d.code);
    expect(displayName(p), '명동');
    expect(regionNameFor(p), '중구', reason: '서버(1단계)에는 가까운 프리셋 동네 이름만');
  });
}
