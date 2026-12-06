import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/location.dart';
import '../data/places.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/korean.dart';
import '../ui/widgets.dart';
import 'location_consent.dart';
import 'place_picker.dart';

/// 첫 실행 안내 4장: 소개 → 점수 → 제일 좋은 시간 → 위치 동의(지금 있는 동네 기온).
/// 동의하지 않거나 위치를 못 찾으면 그 장에서 동네를 직접 고른다. 민감 항목은 설정에서 고른다.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pager = PageController();
  int _page = 0;
  final List<Place> _picked = [];
  _Locate _locate = _Locate.ask;
  String? _failMessage;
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
    switch (_locate) {
      case _Locate.ask:
        return _agree();
      case _Locate.locating:
        return;
      case _Locate.found:
        return _start(AppScope.read(context).places);
      case _Locate.pick:
        break;
    }
    if (_picked.isEmpty) {
      showAppSnack(context, '동네를 하나 이상 골라 주세요');
      return;
    }
    await _start(_picked);
  }

  Future<void> _start(List<Place> places) async {
    setState(() => _saving = true);
    final app = AppScope.read(context);
    await app.completeOnboarding(picked: places, sens: app.sensitivity);
  }

  /// 동의 → 시스템 권한 → 위치를 동으로 바꾸고 그 날씨까지 받아 온다(locateAndShow).
  Future<void> _agree() async {
    final app = AppScope.read(context);
    setState(() => _locate = _Locate.locating);
    await app.setLocationConsent(true);
    final r = await app.locateAndShow(force: true);
    if (!mounted) return;
    setState(() {
      if (r is LocationOk) {
        _locate = _Locate.found;
      } else {
        _locate = _Locate.pick;
        _failMessage = r is LocationFail ? r.message : null;
      }
    });
  }

  Future<void> _refuse() async {
    await AppScope.read(context).setLocationConsent(false);
    if (mounted) setState(() => _locate = _Locate.pick);
  }

  Future<void> _pickMore() async {
    final p = await pickPlace(context, exclude: _picked);
    if (p != null && mounted) setState(() => _picked.add(p));
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages - 1;
    final label = !last ? '다음' : switch (_locate) { _Locate.ask => '동의하고 시작', _Locate.found => '점수 보러 가기', _ => '시작하기' };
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
                switch (_locate) {
                  _Locate.ask => const _ConsentPage(),
                  _Locate.locating => const _PageBody(title: ['지금 계신 곳을', '찾고 있어요'], sub: '잠깐이면 돼요.', art: SizedBox()),
                  _Locate.found => const _HerePage(),
                  _Locate.pick => _SetupPage(
                      picked: _picked,
                      message: _failMessage,
                      onToggle: (p) => setState(() => _picked.contains(p) ? _picked.remove(p) : _picked.add(p)),
                      onMore: _pickMore,
                    ),
                },
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.lg),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PrimaryButton(label: label, onTap: _next, busy: _saving || (last && _locate == _Locate.locating)),
              if (last && _locate == _Locate.ask) TextButton(onPressed: _refuse, child: Text('동의 안 하고 직접 고를게요', style: AppText.label)),
            ]),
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
            Text(keepWords(sub), style: AppText.body.copyWith(color: AppColors.inkSoft)),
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
            Text('날씨, 미세먼지, 자외선, 꽃가루를', style: AppText.headline.copyWith(color: AppColors.inkSoft)),
            Text('점수 하나로 알려 줘요.', style: AppText.headline),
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
            for (final (s, g) in const [(80, '80 이상', '나가자!'), (60, '60 이상', '괜찮아요'), (40, '40 이상', '애매해요'), (20, '20 이상', '웬만하면 집'), (0, '그 아래', '오늘은 집')].map((e) => (e.$1, '${e.$2}   ${e.$3}')))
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
        sub: '시간대별 점수를 보고 나가기 좋은 때를 고르세요.',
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
            HourlyChart(hours: _hours, scores: _scores, nowIndex: 0, bestFrom: 6, height: 110),
          ]),
        ),
      );
}

class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.picked,
    required this.message,
    required this.onToggle,
    required this.onMore,
  });

  final List<Place> picked;
  final String? message;
  final ValueChanged<Place> onToggle;
  final VoidCallback onMore;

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
          Text(keepWords(message == null ? '집, 회사처럼 자주 있는 곳을 골라 주세요. 나중에 바꿀 수 있어요.' : '$message.'), style: AppText.body.copyWith(color: AppColors.inkSoft)),
        ]),
        const SizedBox(height: AppSpace.xl),
        Text('서울', style: AppText.label),
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in seoul) ChoiceChipX(label: p.name, on: picked.contains(p), onTap: () => onToggle(p)),
          for (final p in extra) ChoiceChipX(label: p.name, on: true, onTap: () => onToggle(p)),
          ChoiceChipX(label: '+ 다른 동네', on: false, onTap: onMore, dashed: true),
        ]),
      ],
    );
  }
}

enum _Locate { ask, locating, found, pick }

/// 마지막 장 처음: 위치정보 수집·이용 동의.
class _ConsentPage extends StatelessWidget {
  const _ConsentPage();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.xxl, AppSpace.xl, AppSpace.xl),
        children: [
          LineStagger(children: [
            Text('지금 있는 동네', style: AppText.title),
            Text('날씨부터 볼까요?', style: AppText.title),
            const SizedBox(height: AppSpace.md),
            Text(keepWords('앱을 열 때마다 지금 있는 동을 찾아서 그 점수를 첫 화면에 보여 줘요.'), style: AppText.body.copyWith(color: AppColors.inkSoft)),
          ]),
          const SizedBox(height: AppSpace.xl),
          const ConsentRows(),
          const SizedBox(height: AppSpace.sm),
          Text(keepWords('동의하지 않아도 동네를 직접 골라 쓸 수 있어요. 설정에서 언제든 바꿀 수 있어요.'), style: AppText.caption.copyWith(fontSize: 12.5)),
        ],
      );
}

/// 위치를 찾았을 때: "지금 계신 서초2동은 / 7℃예요"(기온은 큰 숫자).
class _HerePage extends StatelessWidget {
  const _HerePage();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final name = josa(app.place?.name ?? '', '은', '는');
    final temp = app.conditions?.now.temp.round();
    if (temp == null) return _PageBody(title: ['지금 계신 곳은', app.place?.name ?? ''], sub: '날씨는 다음 화면에서 보여 줄게요.', art: const SizedBox());
    return _PageBody(
      title: ['지금 계신', name],
      sub: '',
      // 문장이 "서초2동은 → 7℃예요"로 이어지게 설명은 숫자 아래에 둔다.
      art: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          CountUpText(value: temp, style: AppText.display.copyWith(fontSize: 140)),
          Text('℃예요', style: AppText.title),
        ]),
        const SizedBox(height: AppSpace.md),
        Text(keepWords('지금 나가도 되는지 점수로 보여 줄게요.'), style: AppText.body.copyWith(color: AppColors.inkSoft)),
      ]),
    );
  }
}
