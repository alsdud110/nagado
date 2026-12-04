import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/places.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/widgets.dart';
import 'place_picker.dart';

/// 첫 실행 안내 4장: 소개 → 점수 → 제일 좋은 시간 → 동네·민감도 설정.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pager = PageController();
  int _page = 0;
  final List<Place> _picked = [];
  Sensitivity _sens = const Sensitivity();
  bool _saving = false;

  static const _pages = 4;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _pages - 1) {
      _pager.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    if (_picked.isEmpty) {
      showAppSnack(context, '동네를 하나 이상 골라 주세요');
      return;
    }
    setState(() => _saving = true);
    await AppScope.read(context).completeOnboarding(picked: _picked, sens: _sens);
  }

  Future<void> _pickMore() async {
    final p = await pickPlace(context, exclude: _picked);
    if (p != null && mounted) setState(() => _picked.add(p));
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages - 1;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.md, AppSpace.md, 0),
            child: Row(children: [
              for (var i = 0; i < _pages; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _page ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(color: i == _page ? AppColors.ink : AppColors.line, borderRadius: BorderRadius.circular(4)),
                ),
              const Spacer(),
              if (!last)
                TextButton(
                  onPressed: () => _pager.animateToPage(_pages - 1, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic),
                  child: Text('건너뛰기', style: AppText.label),
                ),
            ]),
          ),
          Expanded(
            child: PageView(
              controller: _pager,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                const _IntroPage(),
                const _ScorePage(),
                const _BestTimePage(),
                _SetupPage(
                  picked: _picked,
                  sens: _sens,
                  onToggle: (p) => setState(() => _picked.contains(p) ? _picked.remove(p) : _picked.add(p)),
                  onMore: _pickMore,
                  onSens: (s) => setState(() => _sens = s),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.lg),
            child: PrimaryButton(label: last ? '시작하기' : '다음', onTap: _next, busy: _saving),
          ),
        ]),
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.title, required this.sub, required this.art});
  final List<String> title;
  final String sub;
  final Widget art;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: AppSpace.xxl),
          LineStagger(children: [
            for (final t in title) Text(t, style: AppText.title),
            const SizedBox(height: AppSpace.md),
            Text(sub, style: AppText.body.copyWith(color: AppColors.inkSoft)),
          ]),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: art)),
        ]),
      );
}

class _IntroPage extends StatelessWidget {
  const _IntroPage();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Spacer(flex: 2),
          WaveText('나가도 돼?', style: AppText.title.copyWith(fontSize: 56, letterSpacing: -2.5, height: 1.1)),
          const SizedBox(height: AppSpace.xl),
          LineStagger(delay: const Duration(milliseconds: 700), children: [
            Text('날씨, 미세먼지, 자외선, 꽃가루.', style: AppText.headline.copyWith(color: AppColors.inkSoft)),
            Text('하나씩 따로 보지 마세요.', style: AppText.headline.copyWith(color: AppColors.inkSoft)),
            Text('점수 하나로 알려 줄게요.', style: AppText.headline),
          ]),
          const Spacer(flex: 3),
        ]),
      );
}

class _ScorePage extends StatelessWidget {
  const _ScorePage();

  @override
  Widget build(BuildContext context) => _PageBody(
        title: const ['100점에서', '감점하는 방식이에요'],
        sub: '비, 기온, 미세먼지, 바람, 자외선, 꽃가루를 따져서 지금 나가기 좋은 정도를 매겨요.',
        art: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          CountUpText(value: 82, style: AppText.display.copyWith(fontSize: 140)),
          const SizedBox(height: AppSpace.lg),
          ScoreMeter(score: 82, color: AppColors.forScore(82)),
          const SizedBox(height: AppSpace.xl),
          LineStagger(delay: const Duration(milliseconds: 400), children: [
            for (final (s, g) in const [(80, '80 이상', '나가자!'), (60, '60 이상', '괜찮아요'), (40, '40 이상', '애매해요'), (0, '그 아래', '웬만하면 집')].map((e) => (e.$1, '${e.$2}   ${e.$3}')))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 14, height: 3, color: AppColors.forScore(s)),
                  const SizedBox(width: AppSpace.md),
                  Text(g, style: AppText.label.copyWith(color: AppColors.ink)),
                ]),
              ),
          ]),
        ]),
      );
}

class _BestTimePage extends StatelessWidget {
  const _BestTimePage();

  static const _hours = [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20];
  static const _scores = [52, 58, 64, 70, 74, 78, 88, 90, 84, 72, 60, 55];

  @override
  Widget build(BuildContext context) => _PageBody(
        title: const ['오늘 제일 좋은', '시간도 알려 줘요'],
        sub: '시간대별 점수를 보고 산책, 빨래, 운동하기 좋은 때를 고르세요.',
        art: Padding(
          padding: EdgeInsets.zero,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            PopText(
              delay: const Duration(milliseconds: 900),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(4)),
                child: Text('15~17시가 제일 좋아요', style: AppText.label.copyWith(color: Colors.white)),
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            HourlyBars(hours: _hours, scores: _scores, nowIndex: 0, bestFrom: 6, height: 110),
          ]),
        ),
      );
}

class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.picked,
    required this.sens,
    required this.onToggle,
    required this.onMore,
    required this.onSens,
  });

  final List<Place> picked;
  final Sensitivity sens;
  final ValueChanged<Place> onToggle;
  final VoidCallback onMore;
  final ValueChanged<Sensitivity> onSens;

  @override
  Widget build(BuildContext context) {
    final seoul = presetPlaces['서울']!;
    final extra = picked.where((p) => !seoul.contains(p)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.xxl, AppSpace.xl, AppSpace.xl),
      children: [
        LineStagger(children: [
          Text('어디 날씨를', style: AppText.title),
          Text('볼까요?', style: AppText.title),
          const SizedBox(height: AppSpace.md),
          Text('집, 회사처럼 자주 있는 곳을 골라 주세요. 나중에 바꿀 수 있어요.', style: AppText.body.copyWith(color: AppColors.inkSoft)),
        ]),
        const SizedBox(height: AppSpace.xl),
        Text('서울', style: AppText.label),
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in seoul) ChoiceChipX(label: p.name, on: picked.contains(p), onTap: () => onToggle(p)),
          for (final p in extra) ChoiceChipX(label: p.name, on: true, onTap: () => onToggle(p)),
          ChoiceChipX(label: '+ 다른 지역', on: false, onTap: onMore, dashed: true),
        ]),
        const SizedBox(height: AppSpace.xl),
        Text('특히 신경 쓰이는 게 있나요?', style: AppText.headline.copyWith(fontSize: 17)),
        const SizedBox(height: 4),
        Text('고른 항목은 점수에서 더 크게 감점해요.', style: AppText.caption.copyWith(fontSize: 13)),
        const SizedBox(height: AppSpace.md),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChipX(label: '미세먼지', on: sens.dust, onTap: () => onSens(sens.copyWith(dust: !sens.dust))),
          ChoiceChipX(label: '더위', on: sens.heat, onTap: () => onSens(sens.copyWith(heat: !sens.heat))),
          ChoiceChipX(label: '추위', on: sens.cold, onTap: () => onSens(sens.copyWith(cold: !sens.cold))),
          ChoiceChipX(label: '꽃가루', on: sens.pollen, onTap: () => onSens(sens.copyWith(pollen: !sens.pollen))),
        ]),
      ],
    );
  }
}
