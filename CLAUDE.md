# 나가도 돼? (nagado)

날씨·미세먼지·자외선·꽃가루를 **외출 점수 0~100 하나**로 보여 주는 무료 Flutter 앱(Android/iOS).
공공데이터(data.go.kr) 6종을 Supabase 가 매시간 모아 두고, 앱은 Supabase 함수 하나만 읽는다.

- 패키지: `com.nagado.app` / Flutter 3.47, Dart 3.13
- 이 폴더는 독립 git 저장소다(루트 = `basic/nagado`). 상위 `D:/20210701/vscode` 에서는 통째로 추적 안 됨.

## 명령

```bash
flutter analyze                     # 0건 유지
flutter test                        # score_test, repository_test
flutter run --dart-define-from-file=config/supabase.json   # 실제 데이터
flutter run                         # 설정 파일 없이 → 예시 데이터 모드
```

- `config/supabase.json`(gitignore됨)에 `SUPABASE_URL`, `SUPABASE_ANON_KEY`(publishable 키). 형식은 `config/supabase.example.json`.
- 주소·키가 없으면 `SupabaseRepository.fromEnvironment()`가 null → `SampleRepository`(시나리오 5종)로 동작하고 화면에 "예시 데이터" 배지가 뜬다.

## 구조

```
lib/
  data/   models · score(점수 공식) · places(동네 프리셋, KMA 격자 변환) · repository(Sample/Supabase, 응답 파서)
          app_state(ChangeNotifier + prefs, 동네별 캐시) · location(geolocator) · sample_data
  screens/ onboarding · today · places · settings · place_picker
  theme/tokens.dart   색·간격·글꼴 토큰 (화면 코드에 리터럴 금지)
  ui/  motion.dart(스낵바·토스트·팝업·시트·SpringPop·LinearSpinner) · text_anim.dart(텍스트 애니메이션 10종) · widgets · korean(josa)
supabase/
  migrations/0001_init.sql   테이블 + RLS + 동네 시드 + Vault 비밀값 + today_conditions()
  migrations/0002_cron.sql   pg_cron 매시 45분 collect 호출
  migrations/0003_spots.sql  현재 위치용: areas·spots·stations·sun_grid + spot_conditions() + Vault nagado_collect_url
  migrations/0005_widget_rain.sql 두 함수의 시간별 응답에 pcp(강수량 mm) 추가 — 위젯용
  migrations/0004_areas.sql  시군구 256곳 + 격자 범위(자동 생성: node tool/build_areas_sql.js assets/dong.json ...)
  functions/collect/index.ts 수집 Edge Function (Deno). 본문 {} = 프리셋 전체, {spot:{nx,ny,area_no}} = 한 곳
tool/  build_dong.js(행정동 경계 → assets/dong.json) · build_areas_sql.js(→ 0004_areas.sql)
```

## 데이터 파이프라인

| API (data.go.kr) | 주소 / 오퍼레이션 | 쓰는 값 |
|---|---|---|
| 기상청 단기예보 | `1360000/VilageFcstInfoService_2.0` `getVilageFcst`, `getUltraSrtNcst` | TMP POP PTY PCP WSD REH, 실황 T1H 등 |
| 에어코리아 대기오염 | `B552584/ArpltnInforInqireSvc` `getMsrstnAcctoRltmMesureDnsty` | pm10Value, pm25Value |
| 에어코리아 측정소 | `B552584/MsrstnInfoInqireSvc` `getMsrstnList` | 측정소 좌표(dmX=위도, dmY=경도, WGS84) |
| 생활기상지수(4.0) | `1360000/LivingWthrIdxServiceV5` `getUVIdxV5` | h0~h75 (3시간 단위 자외선) |
| 꽃가루농도위험지수(3.0) | `1360000/HealthWthrIdxServiceV3` `getPinePollenRiskIdxV3` 등 | today~twodaysaftertomorrow (0~3) |
| 천문연 출몰시각 | `B090041/openapi/service/RiseSetInfoService` `getLCRiseSetInfo` | sunrise/sunset (XML 전용) |

- 수집 함수는 pg_cron 이 매시 45분 호출. 헤더 `x-collect-secret` 를 Vault `nagado_collect_secret` 와 비교해서 막는다(Verify JWT 는 끔).
- 결과 요약은 `collect_runs`(counts / failed / errors). 디버깅은 여기부터 본다:
  `select ran_at, jsonb_pretty(summary) from collect_runs order by ran_at desc limit 1;`
- 앱 → `POST /rest/v1/rpc/today_conditions {p_region}` (apikey 헤더만). 테이블은 RLS 정책 없음 = anon 직접 조회 불가.
- 현재 위치(동을 찾은 경우) → `POST /rest/v1/rpc/spot_conditions {p_nx, p_ny, p_area}` (격자 + 시군구 코드).
  - 시군구가 `areas` 에 없거나 격자가 그 시군구 범위(±1) 밖이면 null → 앱은 가까운 프리셋 동네로 대신 받는다. 함수가 아직 배포되지 않아 404 가 와도 같다.
  - 날씨가 60분보다 오래됐으면 pg_net 으로 collect 를 그 한 곳만 호출하고 `pending:true` → 앱이 3초 간격으로 최대 8번 다시 묻는다.
  - 남용 방지: 같은 곳은 5분에 한 번, 즉시 수집은 전체 1시간에 300곳까지. Vault `nagado_collect_url` 에 `<PROJECT_REF>` 가 남아 있으면 호출하지 않는다.
  - 자외선은 시군구 코드에 결과가 없으면 시 코드, 그다음 시도 코드로 다시 시도한다(`areaFallbacks`).
  - SQL 검증: Docker `postgres:16` 에 vault·net 가짜 함수(stub)를 만들고 0001→0003→0004 를 실행해 확인했다.
- 확인된 특이사항:
  - 자외선은 V4 오퍼레이션이 폐기됨(V5 만 동작).
  - 광주 `2900000000`·`2914000000` 둘 다 "검색결과 없음"이 나왔다. 미해결이라 추적이 필요하다.
  - 일부 측정소(양천구, 중2동)는 값이 비어 있다. 그래서 `regions.station_alts` 예비 측정소 3곳으로 대체한다.
  - 측정소 목록은 한 번에 다 오지 않는다. `totalCount` 까지 페이지를 넘겨야 한다.
  - 꽃가루는 비시즌에 호출하지 않는다. 소나무·참나무는 3~6월, 잡초는 8~10월이다.
  - 자외선·꽃가루는 06시와 18시에 발표된다.

### 서버 배포 방법 (Supabase CLI 없음 — 대시보드 사용)
- SQL: 대시보드 SQL Editor 에 붙여넣고 Run. 마이그레이션은 여러 번 실행해도 안전하게 작성한다(`if not exists`, `on conflict`).
- Edge Function: Edge Functions → collect → Code 에 `index.ts` 전체 붙여넣고 Deploy.
- 수동 실행: `0002_cron.sql` 맨 아래 `net.http_post(...)` 블록.
- 사용자가 대시보드 작업을 하므로 **실행할 SQL·배포 순서를 그대로 복사할 수 있게** 안내한다. 결과는 사용자가 붙여 준다.

## 점수 공식 (lib/data/score.dart) — 100에서 감점

비 (지금 오는 중 -50 / 강수확률 60% 이상 -30, 30% 이상 -12) · 추위 (15℃ 아래 1℃당 -2, 최대 -50, 체감온도 사용) · 더위 (24℃ 위 1℃당 -5, 최대 -55) ·
미세먼지 (PM10·PM2.5 중 나쁜 쪽: 보통 -5, 나쁨 -25, 매우나쁨 -45) · 바람 (9m/s 이상 -15, 14m/s 이상 -30) · 자외선 (높음 -5, 매우높음 -10, 위험 -15) ·
꽃가루 (높음 -10, 매우높음 -18) · 습함 (25℃ 이상이면서 습도 85% 이상 -8). 민감 항목을 켜면 그 감점이 ×1.4.
등급: 80 이상 나가자! / 60 이상 괜찮아요 / 40 이상 애매해요 / 20 이상 웬만하면 집 / 그 아래 오늘은 집. 추천 시간은 지금 이후 2시간 평균이 가장 높은 구간.

- **결정사항: 점수·추천은 날씨만 본다.** 일몰·어두움은 반영하지 않는다(사용자 결정, 2026-12-04). 일몰은 표시용.
- 빈 값(측정소 점검, 자외선 없음)은 감점 없는 쪽(0·낮음)으로 처리한다 — 후하게 나올 수 있음.
  - 미세먼지만 예외: `pm10`·`pm25` 는 `int?` 라서 0 으로 채우지 않는다. 한쪽만 있으면 그 값으로 등급을 매기고, 둘 다 없으면 `dustGrade == null` → 감점 없이 '측정 없음'으로 표시한다(`dustGradeOf`).

## 디자인·모션 규칙

- 방향: 종이색 기본 배경(등급색 배경은 쓰지 않음 — 사용자 결정 2026-12-04, 등급색은 글자·미터 강조만) + 왼쪽 정렬 거대 숫자 + 스위스 그리드. 카드 대신 가는 구분선, 모서리 4~8, 그림자 없음.
- 글꼴: 한글 문장 LINE Seed KR / 숫자 전용 Bricolage. **Bricolage 에는 한글이 없다** → 한글 텍스트에 쓰지 않는다.
- 금지: 이모지 장식, 그라데이션, 글래스모피즘, 전부 가운데 정렬, 똑같은 카드 그리드.
  - 예외: 홈 화면 위젯 '유리' 스타일만 어두운 반투명 허용(사용자 결정 2026-12-07). 앱 화면에는 쓰지 않는다.
- 모션은 `ui/motion.dart` 것만 쓴다. 기본 SnackBar/showDialog/showModalBottomSheet/RefreshIndicator 쓰지 않는다.
  - 스낵바: 아래에서 올라온다(easeOut), 내려갈 때 easeIn. 행동 결과를 알릴 때 쓴다.
  - 토스트: 제자리에서 페이드. 가벼운 상태 알림에 쓴다.
  - 스낵바·토스트 모두 아주 짧게 떴다 사라진다.
  - 팝업: 살짝 커지며 등장(scale + easeOut).
  - 바텀시트: 아래에서 올라오고 뒤 배경이 어두워진다.
  - 즐겨찾기 별: SpringPop. 로딩: LinearSpinner(일정 속도 회전).
- 텍스트 애니메이션은 `ui/text_anim.dart` 10종, 한 화면에 2개 이하. 전체 규칙은 `app-polish` 스킬.

## 보안·개인정보 (조직 지침 포함)

- 공공데이터 인증키는 Supabase Edge Function Secret `DATA_GO_KR_KEY` 에만 둔다. 코드·로그·응답·채팅에 절대 남기지 않는다(함수의 `mask()` 유지).
- 앱에는 publishable 키만, 그것도 `--dart-define-from-file` 로 주입. 하드코딩 금지.
- 위치는 **앱 안 동의를 받은 뒤에만** 가져온다(`screens/location_consent.dart`). 온보딩이 끝나고 홈에 처음 들어갈 때 팝업으로 묻는다. 바깥을 눌러 닫으면 기록하지 않고 다음에 다시 묻는다. 동의·거부와 그 시각은 prefs `location_consent`·`location_consent_at` 에 남긴다. 설정에서 철회하면 저장된 현재 위치를 지운다.
- 동의했으면 앱을 열 때와 앱으로 돌아올 때마다(2분 간격 제한) 위치를 다시 잡아서, 지금 있는 동네를 맨 앞(오른쪽으로 밀어 고정한 '내 집'이 있으면 그 다음)에 두고 첫 화면에 보여 준다(`AppState.locateAndShow`). 화면에는 '현재 위치' 대신 가장 가까운 동네 이름과 위치 아이콘이 보인다.
- 현재 위치는 **기기 안에서 행정동으로 바꾼다**(`data/dong.dart`, `assets/dong.json` — 전국 3,559개 행정동 경계, 약 1.7MB). 실제 좌표는 바로 버리고, 동 코드·이름·동 중심점만 저장한다. 정확한 위치가 필요해서 Android 는 `ACCESS_FINE_LOCATION` 권한을 쓰고, 정확도는 `LocationAccuracy.medium` 으로 요청한다.
  - 위치 잡기(`location.dart _position`): 1분 안의 마지막 위치가 있으면 바로 쓴다. 없으면 새로 잡는데, 제한 시간은 15초다. 실패하면 30분 안의 마지막 위치를 쓴다.
  - Android 는 `forceLocationManager: true` 로 잡는다. Google 경로는 '위치 정확도 켜기' 팝업을 띄우고, 팝업이 떠 있는 동안 제한 시간이 흘러 실패한다. 이 실패 때문에 다시 돌아와 다시 시도하는 무한 반복이 생겼다.
  - 2분 간격 제한은 성공이 아니라 **시도한 시각** 기준이다.
  - 앱을 열면 저장된 동네 날씨부터 띄우고, 그다음 위치를 찾는다(빈 화면 방지).
  - 앱을 켤 때(`AppState.locateOnLaunch`) 위치를 제때 못 잡으면(`LocationFail.retryable`) 5초 뒤 한 번 더 찾는다. 권한·위치 서비스 실패는 다시 찾지 않는다(권한 팝업 반복 방지).
  - `refresh()` 는 마지막 요청 결과만 화면에 쓴다(`_refreshSeq`). 늦게 끝난 이전 동네 응답이 지금 위치 날씨를 덮어써서 새로고침해야 고쳐지던 문제(2026-12-21).
  - 경계 데이터 다시 만들기: vuski/admdongkor 최신 `HangJeongDong_ver*.geojson` → `node tool/build_dong.js <geojson> assets/dong.json 0.0005`. 출처 표기(SGIS·CC BY 4.0)는 설정 > 데이터 출처에 유지한다.
- 서버에는 5km 격자(nx,ny)와 시군구 코드만 보낸다(`spotFor`). 동 이름과 좌표는 보내지 않는다(위치정보법 이슈 — 출시 전 위치기반서비스사업 신고 여부 KISA 확인 필요).
- 사용자에게는 일반화된 오류 문구, 상세는 `debugPrint`/서버 로그만.

## 검증 (실기기 없을 때)

- 프로젝트를 건드리지 않게 스크래치패드로 `lib assets pubspec.yaml analysis_options.yaml config` 를 복사한다.
- 복사본에서 `flutter create --platforms web .` → `flutter build web --dart-define-from-file=config/supabase.json` 를 실행한다.
- `app-polish/scripts/serve.js <build/web> <port>` 로 띄우고 Playwright 로 390×844 스크린샷을 찍는다.
  Playwright 경로: `C:/Users/20210701/Downloads/haru_reel/work4/node_modules/playwright`.
- 온보딩 건너뛰기: localStorage 에 아래 두 값을 넣는다.
  - `flutter.onboarded=true`
  - `flutter.places=` 장소 목록 JSON 을 문자열로 한 번 더 감싼 값

### 줄바꿈 점검 (iOS 시뮬레이터)
- Flutter 는 한글을 글자 단위로 줄바꿈한다 → 문장 Text 에는 `keepWords()`(`ui/korean.dart`)를 씌운다. 짧은 이름표에는 쓰지 않는다(find.text 가 안 맞는다).
- `integration_test/wrap_shots_test.dart` 가 화면마다 `SHOT:<이름>` 을 찍고 멈춘다. 로그를 보다가 그때 `xcrun simctl io <기기> screenshot` 으로 캡처한다.

### 에뮬레이터(Pixel_7_Pro_API_36)
- `flutter emulators --launch Pixel_7_Pro_API_36` → `flutter run -d emulator-5554 --dart-define-from-file=config/supabase.json`
- 처음 상태로 되돌리기: `adb shell pm clear com.nagado.app` (prefs·권한 초기화)
- **위치 넣기: `adb emu geo fix` 는 OK 라고만 하고 반영되지 않을 때가 있다.** 테스트 제공자를 쓴다:
  `adb shell appops set com.android.shell android:mock_location allow` 후 `fused`·`gps` 각각
  `cmd location providers add-test-provider <p>` → `set-test-provider-enabled <p> true` →
  `set-test-provider-location <p> --location 37.7640,128.8996 --accuracy 10` (강릉역). 확인: `dumpsys location | grep "last location"`
- 화면 1440×3120. 탭 좌표 = 스크린샷 표시 좌표 × 1.21.

## git

- 커밋/푸시는 조직 정책상 직접 하지 않는다 → 사용자가 실행할 `!` 명령으로 안내.
- 저장소에 올리면 안 되는 것: `config/supabase.json`, `build/`.

## 남은 일

- [x] 알림(2026-12-04, 기기 안 예약 — 서버 푸시 아님, 사용자 결정): `data/alerts.dart`. 기본값 꺼짐, 켤 때 권한 요청.
  - 아침: 정한 시각에 매일 '외출 점수를 확인해 보세요'(점수는 안 들어감 — 앱은 오늘 날씨만 받아 둔다).
  - 비: 날씨를 받을 때 3시간 안 비 소식(PTY 또는 POP≥60)이면 1시간 전으로 예약. 같은 비 소식은 한 번만(prefs `rain_alert_for`). 앱을 안 열면 비 알림은 없다.
  - `flutter_local_notifications` 는 22.3.3 고정: 23.x 는 compileSdk 37 필요(AGP 권장 36 초과). 시간대는 Asia/Seoul 고정.
  - [ ] 실기기에서 실제로 울리는지 확인(시뮬레이터에서는 권한 팝업까지만 가능)
- [x] 홈 화면 위젯(2026-12-07): 정사각형 2×2, 종이·유리 두 종류를 위젯 고르는 화면에서 고른다. 시안: https://claude.ai/artifact/5ibTawrpzT2Td9tFP7AjBV (1안 = 나쁜 것만, 비 → 꽃가루 → 자외선 → 기온·미세먼지)
  - 내용 계산은 Dart(`data/widget_summary.dart`): 지금부터 오늘 끝까지 시간마다 미리 계산 → `home_widget_sync.dart` 가 `nagado_widget` 키로 저장. 위젯은 지금 시각 칸을 그린다.
  - **위젯·홈 화면은 늘 지금 위치**(사용자 결정 2026-12-07). '내 집'은 목록·시트에서 알아보게 하는 표시(집 아이콘, 목록 맨 위)일 뿐 위젯을 바꾸지 않는다. 지금 위치를 모를 때(동의 안 함·위치 실패)만 내 집, 그것도 없으면 목록 맨 앞(`AppState._widgetTarget`, `_here`).
  - 날짜는 기기 기준(서버 fetchedAt 은 마지막 수집 시각이라 며칠 전일 수 있다).
  - Android: `kotlin/.../NagadoWidgets.kt`, `res/layout/widget_paper|glass.xml`. 매시 정각 다시 그리기는 `HomeWidget.scheduleWidgetUpdates`(매니페스트에 HomeWidgetScheduledUpdateReceiver). 유리는 흐림 불가 → 어두운 55%. 에뮬레이터에서 확인함.
  - iOS(2026-12-07 시뮬레이터 확인): `ios/NagadoWidget/NagadoWidget.swift`. 타깃·App Group·글꼴은 프로젝트에 들어 있다(설정 내용은 `ios/NagadoWidget/README.md`).
    - 확인함: 앱을 열면 동 이름·점수·두 줄 표시, 현재 위치면 위치 화살표, 날짜가 지나면 '앱을 열면 / 오늘 점수를 받아 와요', 정각에 다음 칸으로 넘어감(10시 → 11시), 글꼴 적용.
    - 글꼴 상수는 PostScript 이름(`LINESeedSansKR-Bold` 등). 긴 줄('지금 비 · 시간당 1mm 미만')은 `minimumScaleFactor(0.8)` 로 줄여 잘림 방지.
    - 투명·틴트 홈 화면: 시스템이 글자를 한 색으로 바꾸므로 `NagadoTile` 이 내용을 이미지로 그려 풀 컬러로 보여 준다. 종이는 종이로 남고 유리는 시스템 유리 + 시안 색 글자(시안 'iPhone 진짜 흐림'과 같음).
    - 한계: 기본 홈 화면에서는 유리가 배경화면을 비추지 못해 회색 판처럼 보인다(iOS 위젯 한계). 그대로 두기로 함(사용자 결정 2026-12-07, 단색으로 바꾸지 않음).
    - 위치 변화 E2E(2026-12-07): `tool/widget_location_check.sh <시뮬레이터 UDID>` → `integration_test/widget_location_test.dart`. 강릉↔서울 이동, 내 집 고정·풀기, 동의 철회, 맨 앞 지우기 10단계에서 위젯 값이 지금 위치를 따라가는지 본다(10/10 통과). `SHOT_DIR=<폴더>` 를 주면 동네 화면을 캡처한다.
      - 고친 것: 위젯이 '날씨를 새로 받을 때'만 바뀌어서 목록 변경·민감 항목 변경·**위치 동의 철회** 뒤에도 이전 값(철회 뒤엔 현재 동네 이름)이 남았다 → `AppState._syncWidgetNow()`. 단위 테스트 `app_state_test.dart` '홈 화면 위젯은 늘 지금 위치, 모르면 내 집'.
      - 시뮬레이터 주의: 위치 권한은 설치된 앱에만 줄 수 있다(스크립트가 먼저 설치 후 허용). 스낵바 문구는 keepWords 문자 때문에 find.textContaining 으로 못 찾는다. 앱을 지우면 홈 화면 위젯도 사라진다.
    - [ ] 실기기에서 App Group 서명 확인(첫 출시 빌드 때 Xcode 자동 서명이 App Group 을 App ID 에 붙이는지)
  - 강수량(mm)은 `0005_widget_rain.sql` 실행 후부터 나온다(그 전엔 숫자 없이 '지금 비').
- [ ] 광주 자외선 areaNo 해결 — 경계 데이터상 광주·전남이 '전남광주통합특별시'(코드 12xxx)로 바뀌었다. 옛 코드(29·46) 대신 새 코드로 시도해 볼 것
- [ ] 꽃가루 실데이터 확인 (3월 이후)
- [ ] 출시 전 위치기반서비스 신고 여부 확인, 스토어 자료
- [x] 앱 아이콘·스플래시(2026-12-06, 시안 A '점수 하나'): 원본은 `tool/brand_art_test.dart` 가 앱 글꼴로 그린다 → `assets/brand/`(앱 번들엔 안 들어감). pubspec 의 flutter_launcher_icons·flutter_native_splash 설정으로 생성. 안드로이드 실기기 모양은 미확인
- [x] 동 단위 날씨 서버 배포(2026-12-04): 0003·0004 실행, collect 재배포. 강릉(93,132,5115000000)으로 즉시 수집 성공(errors 없음), 실제 데이터 웹 빌드에서 '교2동' 확인.
- [ ] 실기기에서 확인: 정확한 위치 권한 팝업, 안드로이드 12+ '대략적 위치'만 허용했을 때 동이 맞는지
- [ ] 공공 API 일일 호출 한도: 사용자가 늘면 운영계정 신청(현재 위치 요청 한 곳당 1시간에 약 3~6번 호출)
- [ ] 동네 프리셋 확장 시 `places.dart` 와 `0001_init.sql` 시드(격자·행정코드)를 함께 수정
