import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/location.dart';
import '../data/places.dart';
import '../data/repository.dart';
import '../data/sample_data.dart';
import '../data/score.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/ad_banner.dart';
import '../ui/korean.dart';
import '../ui/widgets.dart';
import 'location_consent.dart';
import 'place_picker.dart';

/// 저장한 동네 목록. 밀어서 '내 집' 고정·지우기, 누르면 그 동네를 첫 화면에.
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
          LineStagger(
            children: [
              Text('내 동네', style: AppText.title),
              const SizedBox(height: 4),
              Text('${keepWords('오른쪽으로 밀면 내 집으로 고정하고,')}\n${keepWords('왼쪽으로 밀면 지워요')}', style: AppText.body.copyWith(color: AppColors.inkSoft)),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          LineStagger(
            children: [
              for (var i = 0; i < app.places.length; i++)
                Padding(
                  padding: EdgeInsets.zero,
                  // 동네로 키를 줘서, 지운 뒤 다음 행이 열린 상태를 물려받지 않게 한다.
                  child: _PlaceRow(key: ValueKey(app.places[i]), index: i),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          Row(
            children: [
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
            ],
          ),
          const SizedBox(height: AppSpace.xl),
          const AdBanner(),
        ],
      ),
    );
  }
}

/// 왼쪽으로 밀면 오른쪽에 빨간 휴지통(지우기), 오른쪽으로 밀면 왼쪽에 집 버튼('내 집' 고정)이 나온다.
class _PlaceRow extends StatefulWidget {
  const _PlaceRow({super.key, required this.index});
  final int index;

  @override
  State<_PlaceRow> createState() => _PlaceRowState();
}

class _PlaceRowState extends State<_PlaceRow> {
  static const _action = 72.0;
  double _dx = 0;
  bool _dragging = false;

  /// 놓았을 때 절반 넘게 밀었거나 빠르게 튕겼으면 그쪽 버튼을 연 채로 둔다.
  void _settle(double velocity) => setState(() {
    _dragging = false;
    final open = _dx.abs() > _action / 2 || velocity.abs() > 300;
    _dx = open && _dx != 0 ? _action * _dx.sign : 0;
  });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final index = widget.index;
    final p = app.places[index];
    final isHome = p == app.home;
    // 실제 데이터면 동네별로 받아 둔 값, 예시 모드면 예시 데이터로 점수를 보여 준다.
    final c = app.cached(p) ?? (app.isLive ? null : sampleConditions(app.scenario, p.name));
    final score = c == null ? null : OutingScore.at(c, c.nowIndex, app.sensitivity).score;
    final gradeLabel = score == null ? '불러오는 중' : Grade.of(score).label;
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            alignment: Alignment.centerLeft,
            child: Text(score == null ? '–' : '$score', style: AppText.display.copyWith(fontSize: 40, letterSpacing: -2, color: score == null ? AppColors.inkFaint : AppColors.forScore(score))),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isHome) ...[const Icon(Icons.home_rounded, size: 16, color: AppColors.ink, semanticLabel: '내 집'), const SizedBox(width: 4)],
                    Flexible(
                      child: Text(displayName(p), style: AppText.body.copyWith(fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                    // 지금 있는 곳: 오늘 화면 기온 옆과 같은 실시간 점
                    if (p.isCurrent) ...[const SizedBox(width: 8), const LiveDot(size: 6)],
                  ],
                ),
                Text([if (isHome) '내 집', if (p.isCurrent) '현재 위치', if (p.area != null) p.area!.split(' ').last, gradeLabel].join(' · '), style: AppText.caption.copyWith(fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
    // 누를 때 줄어드는 효과는 뒤 버튼까지 함께 건다. 줄만 줄이면 양옆으로 버튼 색이 띠처럼 비친다.
    return PressScale(
      // 열려 있으면 행을 눌러 닫기만 한다.
      onTap: () => _dx != 0 ? setState(() => _dx = 0) : app.selectPlace(index),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: Row(
                children: [
                  _ActionBox(
                    width: _action,
                    color: AppColors.ink,
                    icon: isHome ? Icons.home_outlined : Icons.home_rounded,
                    label: isHome ? '내 집 고정 풀기' : '내 집으로 고정',
                    onTap: () => _toggleHome(context, p),
                  ),
                  const Spacer(),
                  _ActionBox(width: _action, color: AppColors.forScore(10), icon: Icons.delete_outline_rounded, label: '지우기', onTap: () => _delete(context)),
                ],
              ),
            ),
            GestureDetector(
              onHorizontalDragStart: (_) => setState(() => _dragging = true),
              onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(-_action, _action)),
              onHorizontalDragEnd: (d) => _settle(d.velocity.pixelsPerSecond.dx),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _dx),
                duration: _dragging ? Duration.zero : Motion.sheet,
                curve: Curves.easeOutCubic,
                builder: (_, v, child) => Transform.translate(offset: Offset(v, 0), child: child),
                child: row,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleHome(BuildContext context, Place p) async {
    final app = AppScope.read(context);
    final pin = p != app.home;
    setState(() => _dx = 0);
    if (!await app.toggleHome(p)) {
      if (context.mounted) showAppSnack(context, '지금 있는 동네를 찾지 못해서 고정할 수 없어요');
      return;
    }
    if (context.mounted) showAppToast(context, pin ? '${josa(p.name, '을', '를')} 내 집으로 고정했어요' : '내 집 고정을 풀었어요');
  }

  Future<void> _delete(BuildContext context) async {
    final app = AppScope.read(context);
    if (app.places.length <= 1) {
      setState(() => _dx = 0);
      showAppSnack(context, '동네는 하나 이상 있어야 해요');
      return;
    }
    // 지우면 이 행이 사라지므로 알림을 먼저 띄운다.
    showAppSnack(context, '${josa(app.places[widget.index].name, '을', '를')} 지웠어요');
    await app.removePlace(widget.index);
  }
}

class _ActionBox extends StatelessWidget {
  const _ActionBox({required this.width, required this.color, required this.icon, required this.label, required this.onTap});
  final double width;
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: width,
      color: color,
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, semanticLabel: label),
    ),
  );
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
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.ink, width: 1.2),
      ),
      child: Text(label, style: AppText.label.copyWith(color: AppColors.ink, fontSize: 14.5)),
    ),
  );
}
