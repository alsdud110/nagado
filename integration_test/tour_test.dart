// 시연용 둘러보기: 새로 설치한 앱을 사람처럼 천천히 눌러 본다(시뮬레이터 화면 녹화용).
// 실행: xcrun simctl privacy <기기> grant location com.nagado.app 후
//   flutter test integration_test/tour_test.dart -d <기기> --dart-define-from-file=config/supabase.json
// 시스템 팝업(위치·알림 권한)은 앱 밖이라 누를 수 없다 → 위치는 미리 허용하고, 알림 스위치는 건드리지 않는다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nagado/main.dart' as app;
import 'package:nagado/ui/widgets.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('둘러보기', (t) async {
    // 실제 시간만큼 기다리며 화면을 그린다(녹화에 애니메이션이 그대로 담기게).
    Future<void> idle([int ms = 1200]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    }

    Future<void> waitFor(Finder f, {int seconds = 30}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (f.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) fail('안 나타남: $f');
        await idle(250);
      }
    }

    Future<void> tap(Finder f, [int after = 1200]) async {
      await waitFor(f);
      await t.tap(f.first, warnIfMissed: false);
      await idle(after);
    }

    Future<void> scroll(Finder on, double dy) async {
      await t.timedDrag(on.first, Offset(0, dy), const Duration(milliseconds: 700), warnIfMissed: false);
      await idle(900);
    }

    Finder on(String s) => find.text(s).hitTestable();

    app.main();
    await idle(2500);

    // 1) 온보딩 네 장
    for (var i = 0; i < 3; i++) {
      await tap(on('다음'), 1800);
    }
    await tap(on('동의하고 시작'), 500);
    await waitFor(on('점수 보러 가기'));
    await idle(1500);
    await tap(on('점수 보러 가기'), 3500);

    // 2) 홈: 지금 점수 → 감점 팝업, 화살표로 시간 넘기기
    await waitFor(on('지금 나가도 돼?'));
    await idle(2500);
    await tap(on('/ 100'), 1500);
    await tap(find.byTooltip('다음 시간').hitTestable());
    await tap(find.byTooltip('다음 시간').hitTestable());
    await tap(find.byTooltip('이전 시간').hitTestable());
    await tap(on('닫기'), 900);

    // 3) 시간대별 그래프 누르기
    await scroll(on('지금 나가도 돼?'), -420);
    final chart = find.byType(HourlyChart).hitTestable();
    await waitFor(chart);
    await t.tapAt(t.getCenter(chart.first) + Offset(-t.getSize(chart.first).width * 0.3, 0));
    await idle(1500);
    await tap(find.byTooltip('다음 시간').hitTestable());
    await tap(on('닫기'), 900);
    await scroll(on('지금 상태'), 500);

    // 4) 동네 바꾸기 → + 다른 동네 → 강원 → 강릉시 → 교2동
    await tap(find.byIcon(Icons.keyboard_arrow_down_rounded).hitTestable(), 1500);
    await tap(on('+ 다른 동네'), 1500);
    await tap(on('강원특별자치도'));
    await tap(on('강릉시'));
    await tap(on('교2동'), 1500);
    await waitFor(on('교2동'));
    await idle(4000); // 처음 보는 동은 서버가 그 자리에서 받아 와서 조금 걸린다
    await tap(find.byTooltip('새로고침').hitTestable(), 3000);

    // 5) 동네 탭 → 부산 해운대구 우1동 추가
    await tap(on('동네'), 1800);
    await tap(on('+ 동네 추가'), 1500);
    await tap(on('부산광역시'));
    await tap(on('해운대구'));
    await tap(find.byIcon(Icons.arrow_back_rounded).hitTestable()); // 뒤로 한 번 갔다가
    await tap(on('해운대구'));
    await tap(on('우1동'), 3500);

    // 6) 설정: 추위 민감 켜기, 점수 계산 방법·데이터 출처
    await tap(on('설정'), 1500);
    await tap(find.byType(Switch).hitTestable().at(2), 1200); // 추위
    await scroll(on('위치'), -500);
    await tap(on('점수 계산 방법'), 2500);
    await t.tapAt(const Offset(20, 80)); // 바깥을 눌러 닫기
    await idle(900);
    await tap(on('데이터 출처'), 2500);
    await t.tapAt(const Offset(20, 80));
    await idle(900);

    // 7) 오늘로 돌아와 마무리
    await tap(on('오늘'), 4000);
  });
}
