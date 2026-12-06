import 'package:flutter/material.dart';

import '../data/score.dart';

/// 디자인 방향: "날씨 색 한 장 위의 거대한 숫자 하나" — 스위스 그리드, 왼쪽 정렬, 출발 안내판 같은 숫자.
///
/// - 색: 지배색은 지금 점수 구간의 색(화면 전체를 채움), 강조는 잉크 하나, 나머지는 중립색.
/// - 글꼴 두 개: LINE Seed KR(문장) · Bricolage(숫자 전용).
/// - 간격: 4의 배수만.
/// - 카드·그림자·이모지 장식 없음. 구획은 가는 선(rule)으로 나눈다.
abstract final class AppColors {
  static const ink = Color(0xFF15191F);
  static const inkSoft = Color(0xFF4E5662);
  static const inkFaint = Color(0xFF7D8591);
  static const paper = Color(0xFFF2EFE9);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFDCD7CE);

  /// 색 면 위의 가는 선.
  static const rule = Color(0x2915191F);

  /// 실시간 표시 점(LiveDot).
  static const live = Color(0xFF1FA463);

  /// 점수 구간별 (면 색, 글자 강조색). 글자 강조색은 면 색 위에서 AA 대비를 만족하도록 어둡게 잡았다.
  static (Color bg, Color fg) grade(Grade g) => switch (g) {
        Grade.great => (const Color(0xFFBFE6CC), const Color(0xFF145C3A)),
        Grade.good => (const Color(0xFFC3E2EA), const Color(0xFF155867)),
        Grade.meh => (const Color(0xFFF3DFA2), const Color(0xFF6E4D05)),
        Grade.stay => (const Color(0xFFF2C7B0), const Color(0xFF8A3512)),
        Grade.home => (const Color(0xFFEDB9B9), const Color(0xFF8C2323)),
      };

  static Color forScore(int score) => grade(Grade.of(score)).$2;
}

abstract final class AppSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0, xxxl = 48.0;
}

abstract final class AppText {
  static const family = 'LINESeedKR';
  static const numberFamily = 'Bricolage';

  /// 숫자 전용(점수·기온·시각).
  static const number = TextStyle(fontFamily: numberFamily, fontWeight: FontWeight.w700, height: 0.9, letterSpacing: -6, color: AppColors.ink, fontFeatures: [FontFeature.tabularFigures()]);
  static const display = TextStyle(fontFamily: numberFamily, fontSize: 168, fontWeight: FontWeight.w700, height: 0.86, letterSpacing: -9, color: AppColors.ink);
  static const title = TextStyle(fontFamily: family, fontSize: 28, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.8, color: AppColors.ink);
  static const headline = TextStyle(fontFamily: family, fontSize: 20, fontWeight: FontWeight.w700, height: 1.4, letterSpacing: -0.4, color: AppColors.ink);
  static const body = TextStyle(fontFamily: family, fontSize: 15, height: 1.55, color: AppColors.ink);
  static const label = TextStyle(fontFamily: family, fontSize: 13, fontWeight: FontWeight.w700, height: 1.3, color: AppColors.inkSoft);
  static const caption = TextStyle(fontFamily: family, fontSize: 12, height: 1.35, color: AppColors.inkFaint);
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.ink, fontFamily: AppText.family);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.paper,
    splashFactory: NoSplash.splashFactory,
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : AppColors.line),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
