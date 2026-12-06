// 스토어 홍보 스크린샷: store/raw/ 의 앱 화면 캡처를 휴대폰 틀에 넣고 위에 문구를 얹는다.
// 실행: flutter test tool/store_marketing_test.dart
// 결과: store/ios/0N.png (1206×2622, App Store 'Dynamic Island 지원 iPhone' 칸), store/play/0N.png (1080×1920, Play 9:16)
// 캡처 다시 찍기: integration_test/store_shots_test.dart (docs/STORE_RELEASE.md 참고).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/theme/tokens.dart';

/// (캡처 파일, 큰 문구 두 줄 — [형광펜]으로 감싼 부분을 강조, 설명 한 줄)
const _slides = [
  ('01.png', '지금 나가도 될까요?\n[점수 하나]로 답해요', '날씨·미세먼지·자외선·꽃가루를 모아 0~100으로 보여 줘요'),
  ('02.png', '왜 그 점수인지\n[바로] 보여요', '무엇 때문에 몇 점이 깎였는지 시간마다 넘겨 보세요'),
  ('03.png', '전국 3,559개 동\n[어디든] 골라요', '시·도, 시·군·구, 동 순서로 내 동네를 찾아요'),
  ('04.png', '집과 회사 점수를\n[나란히] 봐요', '오른쪽으로 밀면 내 집으로 고정돼요'),
  ('05.png', '계산 방법을\n[모두] 공개해요', '100점에서 무엇을 얼마나 빼는지 앱에서 바로 볼 수 있어요'),
];

class _Slide extends StatelessWidget {
  const _Slide({required this.size, required this.shot, required this.title, required this.sub});
  final Size size;
  final ui.Image shot;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final k = size.width / 1320; // 1320 폭 기준 비율
    final titleStyle = TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 112 * k, height: 1.22, letterSpacing: -5 * k, color: AppColors.ink);
    // 폰 틀: 화면 비율은 캡처와 같게, 틀 두께는 고정.
    // 폰 틀: 문구 아래 남는 높이에 통째로 들어가게(잘리지 않게) 크기를 정한다. 화면 비율은 캡처와 같다.
    final bezel = 26 * k;
    final top = 720 * k;
    final bottom = 120 * k;
    final fitW = (size.height - top - bottom - bezel * 2) * shot.width / shot.height + bezel * 2;
    final phoneW = fitW < size.width * 0.74 ? fitW : size.width * 0.74;
    final screenH = (phoneW - bezel * 2) * shot.height / shot.width;
    return ColoredBox(
      color: AppColors.paper,
      child: Stack(children: [
        Positioned(
          left: 96 * k,
          right: 96 * k,
          top: 150 * k,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 22 * k, height: 22 * k, decoration: const BoxDecoration(color: AppColors.live, shape: BoxShape.circle)),
              SizedBox(width: 16 * k),
              Text('나가도 돼?', style: TextStyle(fontFamily: 'LINESeedKR', fontWeight: FontWeight.w700, fontSize: 44 * k, color: AppColors.inkSoft)),
            ]),
            SizedBox(height: 44 * k),
            for (final line in title.split('\n')) _line(line, titleStyle, k),
            SizedBox(height: 36 * k),
            Text(sub, style: TextStyle(fontFamily: 'LINESeedKR', fontSize: 46 * k, height: 1.4, color: AppColors.inkSoft)),
          ]),
        ),
        Positioned(
          left: (size.width - phoneW) / 2,
          top: top,
          width: phoneW,
          height: screenH + bezel * 2,
          child: DecoratedBox(
            decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(150 * k)),
            child: Padding(
              padding: EdgeInsets.all(bezel),
              child: ClipRRect(borderRadius: BorderRadius.circular(126 * k), child: RawImage(image: shot, fit: BoxFit.cover)),
            ),
          ),
        ),
      ]),
    );
  }

  /// [강조] 부분 아래에 점수 미터 같은 초록 띠를 깐다.
  Widget _line(String line, TextStyle style, double k) {
    final parts = line.split(RegExp(r'[\[\]]'));
    return Text.rich(TextSpan(children: [
      for (var i = 0; i < parts.length; i++)
        if (i.isOdd)
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(left: -4 * k, right: -4 * k, bottom: 10 * k, height: 34 * k, child: ColoredBox(color: AppColors.live.withValues(alpha: 0.35))),
              Text(parts[i], style: style),
            ]),
          )
        else
          TextSpan(text: parts[i], style: style),
    ]));
  }
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  testWidgets('스토어 홍보 스크린샷 만들기', (t) async {
    await t.runAsync(() => _loadFont('LINESeedKR', ['assets/fonts/LINESeedKR-Rg.ttf', 'assets/fonts/LINESeedKR-Bd.ttf']));
    for (final (dir, size) in const [('store/ios', Size(1206, 2622)), ('store/play', Size(1080, 1920))]) {
      Directory(dir).createSync(recursive: true);
      for (final (file, title, sub) in _slides) {
        final shot = (await t.runAsync(() async {
          final codec = await ui.instantiateImageCodec(File('store/raw/$file').readAsBytesSync());
          return (await codec.getNextFrame()).image;
        }))!;
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        final key = GlobalKey();
        await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(key: key, child: SizedBox.fromSize(size: size, child: _Slide(size: size, shot: shot, title: title, sub: sub))),
        ));
        await t.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/$file').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
    }
  });
}
