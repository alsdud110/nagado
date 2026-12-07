# iOS 위젯 (NagadoWidget)

Widget Extension 타깃은 이미 `ios/Runner.xcodeproj` 에 들어 있다(2026-12-07, `xcodeproj` Ruby 젬으로 추가).
따로 Xcode 에서 할 일은 없다. `flutter run` / `flutter build ipa` 가 위젯까지 같이 만든다.

## 들어 있는 설정
- 타깃 `NagadoWidget`(app extension), iOS 17.0, 번들 ID `com.nagado.app.NagadoWidget`, 팀 5G27CPCN56, 자동 서명.
  빌드 설정은 Runner 와 같은 Flutter xcconfig 를 써서 버전·빌드 번호가 앱과 같다.
- App Group `group.com.nagado.app`: `Runner/Runner.entitlements`, `NagadoWidget/NagadoWidget.entitlements`.
  실기기·출시 빌드에서는 Xcode 자동 서명이 App ID 에 App Group 을 붙인다(처음 한 번 Xcode 로 서명 확인 필요할 수 있음).
- Runner 빌드 단계: `Embed Foundation Extensions` 가 `Thin Binary` 보다 위(Flutter 빌드 순환 오류 방지).
- 글꼴: `assets/fonts` 의 LINESeedKR-Bd/Rg, BricolageLatin-Bold 를 참조로 묶고 `Info.plist` UIAppFonts 에 등록.
  코드에는 PostScript 이름을 쓴다: `LINESeedSansKR-Bold`, `LINESeedSansKR-Regular`, `BricolageGrotesque-Bold`.

## 홈 화면 모드별 모양
- 기본(라이트·다크): 종이 = 종이색, 유리 = 어두운 반투명 색 판(뒤 배경화면은 비치지 않는다. iOS 위젯의 한계).
- 투명·틴트(iOS 18+/26): 시스템이 글자를 한 색으로 바꾸고 배경을 지운다 → `NagadoTile` 이 내용을 이미지로 그려
  풀 컬러로 보여 준다. 종이는 종이색 판까지 그려서 종이로 남고, 유리는 시스템 유리판 위에 시안 색 글자.

## 시뮬레이터에서 확인하는 법
- 위젯 데이터: App Group 컨테이너 `Library/Preferences/group.com.nagado.app.plist` 의 `nagado_widget`.
- 위젯이 새로 읽게 하려면 빌드 번호를 바꿔 다시 설치한다(`--build-number=N`). 같은 빌드를 다시 설치하면 타임라인을 다시 만들지 않는다.
