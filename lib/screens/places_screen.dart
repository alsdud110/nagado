import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/location.dart';
import '../data/repository.dart';
import '../data/sample_data.dart';
import '../data/score.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/korean.dart';
import '../ui/widgets.dart';
import 'location_consent.dart';
import 'place_picker.dart';

/// 저장한 동네 목록. 별(대표 동네)을 누르면 스프링으로 톡 튄다.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.xl, AppSpace.xl, 120),
        children: [
          LineStagger(children: [
            Text('내 동네', style: AppText.title),
            const SizedBox(height: 4),
            Text('별표한 곳이 첫 화면에 나와요', style: AppText.body.copyWith(color: AppColors.inkSoft)),
          ]),
          const SizedBox(height: AppSpace.xl),
          LineStagger(children: [
            for (var i = 0; i < app.places.length; i++)
              Padding(
                padding: EdgeInsets.zero,
                child: _PlaceRow(index: i),
              ),
          ]),
          const SizedBox(height: AppSpace.xl),
          Row(children: [
            Expanded(
              child: _AddButton(
                label: '+ 동네 추가',
                onTap: () async {
                  final p = await pickPlace(context, exclude: app.places);
                  if (p == null || !context.mounted) return;
                  final ok = await app.addPlace(p);
                  if (context.mounted) showAppSnack(context, ok ? '${josa(p.name, '을', '를')} 추가했어요' : '이미 있는 동네예요');
                },
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: _AddButton(
                label: '현재 위치',
                onTap: () async {
                  // 동의 전이면 동의부터 받는다(동의하면 그 안에서 위치를 잡는다).
                  if (app.locationConsent != true) {
                    await askLocationConsent(context);
                    return;
                  }
                  final r = await app.locateAndShow(force: true);
                  if (!context.mounted) return;
                  switch (r) {
                    case LocationOk(:final place):
                      showAppSnack(context, '${josa(displayName(place), '을', '를')} 찾았어요');
                    case LocationFail(:final message):
                      showAppSnack(context, message);
                    case null:
                      break;
                  }
                },
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.places[index];
    final starred = index == app.selected;
    // 실제 데이터면 동네별로 받아 둔 값, 예시 모드면 예시 데이터로 점수를 보여 준다.
    final c = app.cached(p) ?? (app.isLive ? null : sampleConditions(app.scenario, p.name));
    final score = c == null ? null : OutingScore.at(c, c.nowIndex, app.sensitivity).score;
    final gradeLabel = score == null ? '불러오는 중' : Grade.of(score).label;
    return PressScale(
      onTap: () => app.selectPlace(index),
      child: GestureDetector(
        onLongPress: () => _confirmDelete(context, index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
          child: Row(children: [
            Container(
              width: 64,
              alignment: Alignment.centerLeft,
              child: Text(score == null ? '–' : '$score',
                  style: AppText.display.copyWith(fontSize: 40, letterSpacing: -2, color: score == null ? AppColors.inkFaint : AppColors.forScore(score))),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(displayName(p), style: AppText.body.copyWith(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(p.isCurrent ? ['현재 위치', if (p.area != null) p.area!.split(' ').last, gradeLabel].join(' · ') : gradeLabel, style: AppText.caption.copyWith(fontSize: 12.5)),
              ]),
            ),
            IconButton(
              onPressed: () async {
                await app.selectPlace(index);
                if (context.mounted) showAppToast(context, '${josa(p.name, '을', '를')} 첫 화면에 보여 줄게요');
              },
              icon: SpringPop(
                active: starred,
                child: Icon(starred ? Icons.star_rounded : Icons.star_outline_rounded, color: starred ? AppColors.ink : AppColors.inkFaint, size: 28),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, int i) async {
    final app = AppScope.read(context);
    if (app.places.length <= 1) {
      showAppSnack(context, '동네는 하나 이상 있어야 해요');
      return;
    }
    final name = app.places[i].name;
    final ok = await showAppPopup<bool>(context, (ctx) => Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${josa(name, '을', '를')} 지울까요?', style: AppText.headline),
            const SizedBox(height: AppSpace.xl),
            Row(children: [
              Expanded(child: TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text('취소', style: AppText.label))),
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text('지우기', style: AppText.label.copyWith(color: AppColors.forScore(10))),
                ),
              ),
            ]),
          ]),
        ));
    if (ok == true) {
      await app.removePlace(i);
      if (context.mounted) showAppSnack(context, '${josa(name, '을', '를')} 지웠어요');
    }
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressScale(
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: AppColors.ink, width: 1.2)),
          child: Text(label, style: AppText.label.copyWith(color: AppColors.ink, fontSize: 14.5)),
        ),
      );
}
