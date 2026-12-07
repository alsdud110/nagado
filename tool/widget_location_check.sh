#!/bin/bash
# 위치를 옮겨 가며 홈 화면 위젯 데이터를 확인한다(iOS 시뮬레이터). integration_test/widget_location_test.dart 와 짝.
# 사용: tool/widget_location_check.sh <시뮬레이터 UDID>
set -u
U=${1:?시뮬레이터 UDID}
cd "$(dirname "$0")/.."
at() { case $1 in gangneung) echo 37.7712,128.8953;; seoul) echo 37.5343,127.127;; esac; }  # 교2동, 성내2동 중심(macOS bash 3.2)
xcrun simctl uninstall "$U" com.nagado.app 2>/dev/null
# 권한은 설치된 앱에만 줄 수 있다 → 시뮬레이터 빌드를 먼저 깔고 허용한 뒤, 테스트 빌드를 그 위에 덮어 설치한다.
[ -d build/ios/iphonesimulator/Runner.app ] || flutter build ios --simulator --debug >/dev/null
xcrun simctl install "$U" build/ios/iphonesimulator/Runner.app
xcrun simctl privacy "$U" grant location-always com.nagado.app
xcrun simctl location "$U" set "$(at gangneung)"
flutter test integration_test/widget_location_test.dart -d "$U" --no-uninstall \
  --dart-define-from-file=config/supabase.json --dart-define=NO_ADS=true 2>&1 |
while IFS= read -r line; do
  case "$line" in
    *MOVE:*) w=${line##*MOVE:}; xcrun simctl location "$U" set "$(at "$w")"; echo "MOVE $w";;
    *SHOT:*) xcrun simctl io "$U" screenshot "${SHOT_DIR:-/tmp}/${line##*SHOT:}.png" >/dev/null 2>&1; echo "SHOT ${line##*SHOT:}";;
    *CHECK:*) echo "CHECK ${line##*CHECK:}";;  # 테스트가 App Group 의 nagado_widget 을 읽어 확인한 값
    *"All tests passed"*|*"Some tests failed"*|*"안 나타남"*|*"EXCEPTION"*) echo "$line";;
  esac
done
