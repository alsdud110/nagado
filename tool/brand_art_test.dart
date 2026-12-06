// 앱 아이콘·스플래시 원본 PNG 를 앱과 같은 글꼴·색으로 그려 assets/brand/ 에 저장한다.
// 실행: flutter test tool/brand_art_test.dart
// 그다음: dart run flutter_launcher_icons && dart run flutter_native_splash:create
// 디자인: 시안 A '점수 하나'(종이색 바탕, 큰 숫자 86, 점수 미터, 유리 칩 안 초록 실시간 점).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/theme/tokens.dart';

const _great = Color(0xFF145C3A); // 80점 이상 글자 강조색(AppColors.grade)

/// 1024 기준 좌표의 아이콘 내용. [dark] 면 투명 바탕 위 밝은 색(iOS 다크 아이콘용).
class _Mark extends StatelessWidget {
  const _Mark({this.dark = false});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? AppColors.paper : AppColors.ink;
    return SizedBox.square(
      dimension: 1024,
      child: Stack(children: [
        Positioned(
          left: 115,
          top: 84,
          child: Container(
            width: 192,
            height: 128,
            decoration: BoxDecoration(
              color: dark ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(64),
              border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.3) : Colors.white, width: 6),
              boxShadow: dark ? null : [BoxShadow(color: AppColors.ink.withValues(alpha: 0.06), spreadRadius: 6)],
            ),
            alignment: Alignment.center,
            child: Container(width: 52, height: 52, decoration: const BoxDecoration(color: AppColors.live, shape: BoxShape.circle)),
          ),
        ),
        Positioned(
          left: 84,
          top: 200,
          child: Text('86', style: TextStyle(fontFamily: 'Bricolage', fontWeight: FontWeight.w700, fontSize: 720, height: 1, letterSpacing: -48, color: fg)),
        ),
        Positioned(left: 115, right: 115, top: 864, height: 13, child: ColoredBox(color: fg.withValues(alpha: dark ? 0.2 : 0.16))),
        Positioned(left: 115, top: 851, width: 678, height: 38, child: ColoredBox(color: dark ? AppColors.live : _great)),
      ]),
    );
  }
}

/// 스플래시 가운데 이미지: 이름 + 점수 미터 + 초록 점. 342pt 폭을 4배로(1368px).
class _SplashMark extends StatelessWidget {
  const _SplashMark();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 1368,
        height: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('나가도 돼?', style: TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 208, height: 1.1, letterSpacing: -10, color: AppColors.ink)),
          const SizedBox(height: 80),
          SizedBox(
            height: 24,
            child: Stack(children: [
              Positioned(left: 0, right: 0, top: 8, height: 8, child: ColoredBox(color: AppColors.ink.withValues(alpha: 0.16))),
              const Positioned(left: 0, top: 0, width: 848, height: 24, child: ColoredBox(color: AppColors.ink)),
            ]),
          ),
          const SizedBox(height: 80),
          Row(children: [
            Container(width: 32, height: 32, decoration: const BoxDecoration(color: AppColors.live, shape: BoxShape.circle)),
            const SizedBox(width: 24),
            const Text('지금 날씨 확인 중', style: TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 52, color: AppColors.inkSoft)),
          ]),
        ]),
      );
}

/// Play 그래픽 이미지(1024×500): 왼쪽에 이름과 한 줄 설명, 오른쪽에 아이콘과 같은 점수 마크.
class _Feature extends StatelessWidget {
  const _Feature();

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.paper,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 72),
          child: Row(children: [
            const Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('나가도 돼?', style: TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 84, height: 1.1, letterSpacing: -4, color: AppColors.ink)),
                SizedBox(height: 20),
                Text('날씨·미세먼지·자외선·꽃가루를\n외출 점수 하나로', style: TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 30, height: 1.45, color: AppColors.inkSoft)),
              ]),
            ),
            const SizedBox(width: 368, height: 368, child: FittedBox(child: _Mark())),
          ]),
        ),
      );
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  final out = Directory('assets/brand')..createSync(recursive: true);

  Future<void> render(WidgetTester t, String name, Size size, Widget child) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    final key = GlobalKey();
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: RepaintBoundary(key: key, child: SizedBox.fromSize(size: size, child: child))),
    ));
    await t.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${out.path}/$name').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// [canvas] 크기 투명 바탕 가운데에 1024 기준 마크를 [scale] 로 줄여 놓는다(안드로이드 안전 영역용).
  Widget fitted(double canvas, double scale, {Color? bg}) => ColoredBox(
        color: bg ?? Colors.transparent,
        child: Center(child: Transform.scale(scale: canvas / 1024 * scale, child: const OverflowBox(maxWidth: 1024, maxHeight: 1024, child: _Mark()))),
      );

  testWidgets('브랜드 이미지 그리기', (t) async {
    await t.runAsync(() async {
      await _loadFont('Bricolage', ['assets/fonts/BricolageLatin-Bold.ttf']);
      await _loadFont('LINESeedKR', ['assets/fonts/LINESeedKR-Bd.ttf']);
    });
    // iOS 기본 아이콘: 종이색으로 꽉 채운 정사각형(모서리는 시스템이 깎는다).
    await render(t, 'icon.png', const Size(1024, 1024), const ColoredBox(color: AppColors.paper, child: _Mark()));
    // iOS 다크 아이콘: 투명 바탕(시스템이 어두운 바탕을 깐다).
    await render(t, 'icon_dark.png', const Size(1024, 1024), const _Mark(dark: true));
    // 안드로이드 적응형 아이콘 앞면: 108dp 중 지름 66dp 원 안에 들어가게 줄인다.
    await render(t, 'icon_foreground.png', const Size(1024, 1024), fitted(1024, 0.55));
    // 안드로이드 12+ 스플래시: 1152 캔버스, 지름 768 원 안.
    await render(t, 'splash_android12.png', const Size(1152, 1152), fitted(1152, 0.6));
    await render(t, 'splash.png', const Size(1368, 520), const _SplashMark());
    // Play 등록용: 그래픽 이미지와 512 아이콘.
    await render(t, 'play_feature.png', const Size(1024, 500), const _Feature());
    await render(t, 'play_icon.png', const Size(512, 512), const ColoredBox(color: AppColors.paper, child: FittedBox(child: _Mark())));
    expect(out.listSync().length, greaterThanOrEqualTo(5));
  });
}
