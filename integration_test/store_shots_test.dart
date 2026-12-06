// 스토어 스크린샷용: 장면마다 'SHOT:<이름>' 을 찍고 멈춘다. 바깥 스크립트가 그때 simctl 로 캡처한다.
// 실행(iPhone 17 Pro Max, 실제 데이터, 광고 끔):
//   flutter test integration_test/store_shots_test.dart -d <기기> --dart-define-from-file=config/supabase.json --dart-define=NO_ADS=true
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nagado/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('스토어 스크린샷', (t) async {
    Future<void> idle([int ms = 1200]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    }

    Future<void> waitFor(Finder f) async {
      final end = DateTime.now().add(const Duration(seconds: 40));
      while (f.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) fail('안 나타남: $f');
        await idle(250);
      }
    }

    Future<void> tap(Finder f, [int after = 1500]) async {
      await waitFor(f);
      await t.tap(f.first, warnIfMissed: false);
      await idle(after);
    }

    Future<void> shot(String name) async {
      await idle(2500); // 숫자·그래프 애니메이션이 끝나게
      // ignore: avoid_print
      print('SHOT:$name');
      await idle(1500);
    }

    Finder on(String s) => find.text(s).hitTestable();

    app.main();
    await idle(2500);
    for (var i = 0; i < 3; i++) {
      await tap(on('다음'));
    }
    await tap(on('동의 안 하고 직접 고를게요'));
    await tap(on('강동구'), 600);
    await tap(on('마포구'), 600);
    await tap(on('시작하기'), 4000);
    await waitFor(on('지금 나가도 돼?'));
    await shot('1_home');

    await tap(on('/ 100'));
    await shot('2_breakdown');
    await tap(on('닫기'), 900);

    await t.timedDrag(on('지금 나가도 돼?').first, const Offset(0, -700), const Duration(milliseconds: 600), warnIfMissed: false);
    await idle(900);
    await shot('3_hourly');

    await tap(on('동네'));
    await tap(on('+ 동네 추가'));
    await tap(on('부산광역시'));
    await tap(on('해운대구'));
    await shot('4_picker');
    await tap(on('우1동'), 2000);
    // 처음 보는 동은 서버가 그 자리에서 받아 와서 시간이 걸린다.
    final end = DateTime.now().add(const Duration(seconds: 40));
    while (find.textContaining('불러오는 중').evaluate().isNotEmpty && DateTime.now().isBefore(end)) {
      await idle(500);
    }

    // 강동구를 오른쪽으로 밀어 '내 집'으로 고정
    await t.drag(on('강동구').first, const Offset(200, 0));
    await idle(800);
    await tap(find.bySemanticsLabel('내 집으로 고정').hitTestable(), 2500);
    await shot('5_places');

    await tap(on('설정'));
    await t.timedDrag(on('위치').first, const Offset(0, -600), const Duration(milliseconds: 600), warnIfMissed: false);
    await idle(900);
    await tap(on('점수 계산 방법'), 2000);
    await shot('6_formula');
  });
}
