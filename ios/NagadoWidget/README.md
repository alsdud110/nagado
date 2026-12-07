# iOS 위젯 설정 (Mac + Xcode, 한 번만)

Windows 에서는 iOS 타깃을 만들 수 없어서 코드만 준비해 두었다. Mac 에서 아래 순서대로 한다.

1. `ios/Runner.xcworkspace` 를 Xcode 로 연다.
2. File > New > Target… > **Widget Extension**
   - Product Name: `NagadoWidget`
   - Include Live Activity / Configuration App Intent: **끔**
   - "Activate scheme?" → Cancel
3. 새로 생긴 `NagadoWidget` 폴더의 기본 `.swift` 파일들을 지우고, 이 폴더의 `NagadoWidget.swift` 를 타깃 `NagadoWidget` 으로 추가한다.
4. NagadoWidget 타깃 > General > Minimum Deployments: **iOS 17.0**
5. App Group (두 타깃 모두):
   - Runner 타깃 > Signing & Capabilities > + Capability > **App Groups** → `group.com.nagado.app`
   - NagadoWidget 타깃에도 같은 App Group 추가
6. 글꼴(선택): `assets/fonts/LINESeedKR-Bd.ttf`, `LINESeedKR-Rg.ttf`, `BricolageLatin-Bold.ttf` 를 NagadoWidget 타깃에 추가하고,
   NagadoWidget 의 Info.plist 에 `Fonts provided by application`(UIAppFonts) 로 세 파일 이름을 넣는다.
   - 코드의 글꼴 이름(`LINESeedKR-Bd`, `LINESeedKR-Rg`, `Bricolage-Bold`)이 실제 PostScript 이름과 다르면 시스템 글꼴로 나온다.
     서체 관리자(Font Book)에서 PostScript 이름을 확인해 `NagadoWidget.swift` 위쪽 상수를 맞춘다.
7. Runner 타깃 > Build Phases 에서 `Embed Foundation Extensions` 가 `Thin Binary` 보다 **위**에 있게 끌어 올린다(Flutter 빌드 순환 오류 방지).
8. `flutter run` → 홈 화면 길게 누르기 → 편집 → 위젯 추가 → "나가도 돼?" → 종이 / 유리 중 고르기.

## 알아 둘 점
- 앱은 `HomeWidget.setAppGroupId('group.com.nagado.app')` 로 같은 그룹에 저장한다(`lib/data/home_widget_sync.dart`).
- **유리 스타일의 한계**: iOS 위젯은 기본 홈 화면에서 배경화면을 비쳐 보이게(흐리게) 할 수 없다.
  기본 모드에서는 어두운 반투명 색 판으로 보이고, iOS 26 에서 홈 화면을 '투명(Clear)'으로 바꾼 사용자에게만 시스템이 유리처럼 그려 준다.
