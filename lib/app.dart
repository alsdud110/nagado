import 'dart:async';

import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'screens/location_consent.dart';
import 'screens/onboarding_screen.dart';
import 'screens/places_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'theme/tokens.dart';
import 'ui/widgets.dart';

class NagadoApp extends StatelessWidget {
  const NagadoApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => AppScope(
        state: state,
        child: MaterialApp(
          title: '나가도 돼?',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          scrollBehavior: const _NoStretch(),
          home: const _Root(),
        ),
      );
}

/// 끝까지 스크롤했을 때 안드로이드 늘어남(stretch)과 iOS 튕김을 모두 끈다.
class _NoStretch extends MaterialScrollBehavior {
  const _NoStretch();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final onboarded = AppScope.of(context).onboarded;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: onboarded ? const HomeShell(key: ValueKey('home')) : const OnboardingScreen(key: ValueKey('onboarding')),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 앱을 열었을 때: 위치 동의를 아직 안 물었으면(온보딩 직후) 묻고,
  /// 동의했으면 위치를 다시 잡아 지금 있는 동네를 보여 준다. 못 잡으면 저장된 동네로.
  Future<void> _start() async {
    final app = AppScope.read(context);
    // 위치를 찾는 동안 빈 화면이 되지 않게, 저장된 동네(지난번 현재 위치 포함) 날씨부터 띄운다.
    if (app.conditions == null && !app.loading) unawaited(app.refresh());
    // 온보딩에서 방금 찾았으면 2분 간격 제한으로 다시 찾지 않는다. 앱을 새로 열면 늘 찾는다.
    if (app.locationConsent == true) {
      await app.locateOnLaunch();
      return;
    }
    if (app.locationConsent == null && mounted) await askLocationConsent(context);
  }

  /// 다른 앱에 갔다가 돌아오면 동네가 바뀌었을 수 있으니 다시 찾는다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) AppScope.read(context).locateAndShow();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: IndexedStack(index: _tab, children: const [TodayScreen(), PlacesScreen(), SettingsScreen()]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(AppSpace.xl, 0, AppSpace.xl, AppSpace.md),
          child: Container(
            height: 62,
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              for (final (i, icon, label) in const [
                (0, Icons.wb_sunny_rounded, '오늘'),
                (1, Icons.place_rounded, '동네'),
                (2, Icons.tune_rounded, '설정'),
              ])
                Expanded(
                  child: PressScale(
                    onTap: () => setState(() => _tab = i),
                    child: Container(
                      color: Colors.transparent,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, size: 22, color: _tab == i ? Colors.white : Colors.white38),
                        const SizedBox(height: 2),
                        Text(label, style: AppText.caption.copyWith(color: _tab == i ? Colors.white : Colors.white38, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}
