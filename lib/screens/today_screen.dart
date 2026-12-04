import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/location.dart';
import '../data/models.dart';
import '../data/score.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/widgets.dart';

/// 메인: 색 면 한 장 위에 거대한 점수 하나.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = app.conditions;
    if (c == null) {
      return Center(
        child: app.error != null
            ? _ErrorView(onRetry: app.refresh)
            : ShimmerText('날씨 확인 중…', style: AppText.headline.copyWith(color: AppColors.inkSoft)),
      );
    }
    final r = OutingScore.at(c, c.nowIndex, app.sensitivity);
    final (bg, fg) = AppColors.grade(r.grade);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOut,
      color: bg,
      child: SafeArea(
        bottom: false,
        // 새로고침은 상단 버튼(일정 속도로 도는 LinearSpinner)으로만 한다.
        child: _Body(key: ValueKey('${c.placeName}-${c.fetchedAt.millisecondsSinceEpoch}-${app.sensitivity.toJson()}'), c: c, r: r, fg: fg),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({super.key, required this.c, required this.r, required this.fg});
  final DayConditions c;
  final ScoreResult r;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scores = OutingScore.allScores(c, app.sensitivity);
    final best = OutingScore.bestWindow(c, scores, c.nowIndex);
    final bestFrom = c.hours.indexWhere((h) => h.hour == best.startHour);
    final headline = OutingScore.headline(c, c.nowIndex, r);
    final tips = OutingScore.tips(c, c.nowIndex, r);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.sm, AppSpace.xl, 128),
      children: [
        _TopBar(c: c),
        const SizedBox(height: AppSpace.xxxl),
        TypewriterText('지금 나가도 돼?', style: AppText.label.copyWith(fontSize: 15, color: AppColors.inkSoft)),
        const SizedBox(height: AppSpace.md),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showBreakdown(context, c, c.nowIndex, r),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            CountUpText(value: r.score, style: AppText.display),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BlurInText(r.grade.label, delay: const Duration(milliseconds: 600), style: AppText.headline.copyWith(color: fg, fontSize: 22)),
                  Text('/ 100', style: AppText.caption.copyWith(fontFamily: AppText.numberFamily, fontSize: 13, color: AppColors.inkSoft)),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: AppSpace.lg),
        ScoreMeter(score: r.score, color: fg),
        const SizedBox(height: AppSpace.xl),
        WordRise(headline, delay: const Duration(milliseconds: 500), textAlign: TextAlign.start, style: AppText.title.copyWith(fontSize: 24)),
        if (tips.isNotEmpty) ...[
          const SizedBox(height: AppSpace.lg),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('챙길 것', style: AppText.label),
            for (var i = 0; i < tips.length; i++)
              PopText(
                delay: Duration(milliseconds: 900 + i * 90),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(border: Border.all(color: AppColors.ink, width: 1.2), borderRadius: BorderRadius.circular(4)),
                  child: Text(tips[i].label, style: AppText.label.copyWith(color: AppColors.ink)),
                ),
              ),
          ]),
        ],
        const SizedBox(height: AppSpace.xxxl),
        SectionHead(
          label: MaskReveal('오늘 시간대별', style: AppText.label),
          trailing: PopText(
            delay: const Duration(milliseconds: 1100),
            child: Text('${best.startHour}–${best.endHour}시  ${best.average}',
                style: AppText.label.copyWith(fontFamily: AppText.numberFamily, color: AppColors.ink, fontSize: 14)),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Text('${best.startHour}~${best.endHour}시가 제일 좋아요', style: AppText.headline),
        const SizedBox(height: AppSpace.lg),
        HourlyBars(
          hours: [for (final h in c.hours) h.hour],
          scores: scores,
          nowIndex: c.nowIndex,
          bestFrom: bestFrom < 0 ? null : bestFrom,
          onTap: (i) => _showBreakdown(context, c, i, OutingScore.at(c, i, app.sensitivity)),
        ),
        const SizedBox(height: AppSpace.sm),
        Text('막대를 누르면 그 시간의 감점 내역을 볼 수 있어요', style: AppText.caption),
        const SizedBox(height: AppSpace.xxxl),
        SectionHead(
          label: MaskReveal('지금 상태', style: AppText.label),
          trailing: Text(_sunsetText(c), style: AppText.label.copyWith(color: AppColors.ink)),
        ),
        const SizedBox(height: AppSpace.sm),
        _Factors(c: c, r: r),
        const SizedBox(height: AppSpace.xl),
        Text('출처: 기상청 · 에어코리아 · 한국천문연구원', style: AppText.caption),
      ],
    );
  }

  static String _sunsetText(DayConditions c) {
    final left = c.sunsetMinutes - c.now.hour * 60;
    if (left <= 0) return '해가 졌어요';
    return '해 지기까지 ${left ~/ 60}시간 ${left % 60}분';
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.c});
  final DayConditions c;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Row(children: [
      PressScale(
        onTap: () => _switchPlace(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (app.place?.isCurrent ?? false) ...[
              const Icon(Icons.near_me_rounded, size: 16, color: AppColors.ink, semanticLabel: '현재 위치'),
              const SizedBox(width: 4),
            ],
            Text(c.placeName, style: AppText.headline.copyWith(fontSize: 18)),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: AppColors.ink),
          ]),
        ),
      ),
      const Spacer(),
      if (c.isSample)
        PressScale(
          onTap: () => showAppToast(context, '실제 API 연결 전 예시 날씨예요'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(border: Border.all(color: AppColors.inkSoft), borderRadius: BorderRadius.circular(4)),
            child: Text('예시 데이터', style: AppText.caption.copyWith(color: AppColors.inkSoft, fontWeight: FontWeight.w700)),
          ),
        ),
      const SizedBox(width: AppSpace.xs),
      SizedBox.square(
        dimension: 44,
        child: app.loading
            ? const Center(child: LinearSpinner(size: 20))
            : IconButton(
                tooltip: '새로고침',
                onPressed: () async {
                  // 현재 위치를 보고 있으면 동네부터 다시 찾는다(그 안에서 날씨도 새로 받는다).
                  final r = (app.place?.isCurrent ?? false) ? await app.locateAndShow(force: true) : null;
                  if (r is! LocationOk) await app.refresh();
                  if (!context.mounted) return;
                  if (r is LocationFail) {
                    showAppSnack(context, '위치를 못 찾아서 이전 동네로 업데이트했어요');
                  } else {
                    showAppToast(context, '방금 업데이트했어요');
                  }
                },
                icon: const Icon(Icons.refresh_rounded, color: AppColors.ink),
              ),
      ),
    ]);
  }

  Future<void> _switchPlace(BuildContext context) async {
    final app = AppScope.read(context);
    final i = await showAppSheet<int>(context, (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.lg, AppSpace.xl, AppSpace.xl),
          children: [
            MaskReveal('어디 날씨를 볼까요?', style: AppText.headline),
            const SizedBox(height: AppSpace.md),
            LineStagger(children: [
              for (var k = 0; k < app.places.length; k++)
                PressScale(
                  onTap: () => Navigator.of(ctx).pop(k),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
                    child: Row(children: [
                      Expanded(child: Text(app.places[k].name, style: AppText.body.copyWith(fontWeight: FontWeight.w700, fontSize: 16))),
                      if (k == app.selected) const Icon(Icons.check_rounded, color: AppColors.ink),
                    ]),
                  ),
                ),
            ]),
          ],
        ));
    if (i != null) await app.selectPlace(i);
  }
}

class _Factors extends StatelessWidget {
  const _Factors({required this.c, required this.r});
  final DayConditions c;
  final ScoreResult r;

  @override
  Widget build(BuildContext context) {
    final h = c.now;
    final u = uvLevel(h.uv);
    final rows = <(String, String, bool)>[
      // (이름, 값, 감점 요인인지)
      ('기온', r.feelsLike != h.temp.round() ? '${h.temp.round()}℃ · 체감 ${r.feelsLike}℃' : '${h.temp.round()}℃', h.temp < 8 || h.temp > 26),
      ('강수확률', '${h.pop}%', h.precip || h.pop >= 30),
      ('미세먼지', r.dustGrade == null ? dustUnknownLabel : dustGradeLabels[r.dustGrade!], (r.dustGrade ?? 0) >= 2),
      ('바람', '${h.wind.round()}m/s', h.wind >= 9),
      ('자외선', uvLevelLabels[u], u >= 2),
      ('꽃가루', c.pollen.label, c.pollen.index >= PollenLevel.high.index),
    ];
    return Column(children: [
      for (final (k, v, bad) in rows)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.rule))),
          child: Row(children: [
            Text(k, style: AppText.body.copyWith(color: AppColors.inkSoft)),
            const Spacer(),
            if (bad) ...[
              Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppColors.ink, shape: BoxShape.circle)),
              const SizedBox(width: AppSpace.sm),
            ],
            RollText(v, style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
          ]),
        ),
    ]);
  }
}

void _showBreakdown(BuildContext context, DayConditions c, int i, ScoreResult r) {
  final (_, fg) = AppColors.grade(r.grade);
  const names = {
    Reason.rain: '비·눈', Reason.pop: '강수확률', Reason.cold: '추위', Reason.hot: '더위', Reason.dust: '미세먼지',
    Reason.wind: '바람', Reason.uv: '자외선', Reason.pollen: '꽃가루', Reason.humid: '습도',
  };
  showAppPopup<void>(context, (ctx) => Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(i == c.nowIndex ? '지금' : '${c.hours[i].hour}시', style: AppText.label),
          const SizedBox(height: AppSpace.sm),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            CountUpText(value: r.score, style: AppText.display.copyWith(fontSize: 72, letterSpacing: -4), duration: const Duration(milliseconds: 600)),
            const SizedBox(width: AppSpace.md),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(r.grade.label, style: AppText.headline.copyWith(color: fg))),
          ]),
          const SizedBox(height: AppSpace.lg),
          Container(height: 1, color: AppColors.line),
          if (r.penalties.isEmpty)
            Padding(padding: const EdgeInsets.only(top: AppSpace.md), child: Text('감점 없이 만점이에요', style: AppText.body))
          else
            LineStagger(children: [
              for (final p in r.penalties)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
                  child: Row(children: [
                    Text(names[p.reason]!, style: AppText.body),
                    const Spacer(),
                    Text('−${p.points}', style: AppText.body.copyWith(fontFamily: AppText.numberFamily, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ]),
          const SizedBox(height: AppSpace.lg),
          SizedBox(
            width: double.infinity,
            child: TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text('닫기', style: AppText.label.copyWith(color: AppColors.ink))),
          ),
        ]),
      ));
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text('날씨를 불러오지 못했어요', style: AppText.headline),
        const SizedBox(height: AppSpace.sm),
        Text('잠시 후 다시 시도해 주세요', style: AppText.body.copyWith(color: AppColors.inkSoft)),
        const SizedBox(height: AppSpace.lg),
        TextButton(onPressed: onRetry, child: Text('다시 시도', style: AppText.label.copyWith(color: AppColors.ink))),
      ]);
}
