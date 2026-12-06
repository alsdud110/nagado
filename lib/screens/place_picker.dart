import 'package:flutter/material.dart';

import '../data/dong.dart';
import '../data/places.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/widgets.dart';

/// 지역 고르기 바텀시트. 시도 → 시군구 → 동 순서로 전국 행정동을 고르고 그 [Place]를 돌려준다.
Future<Place?> pickPlace(BuildContext context, {List<Place> exclude = const []}) =>
    showAppSheet<Place>(context, (ctx) => _PickerSheet(exclude: exclude));

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.exclude});
  final List<Place> exclude;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _index = DongIndex.load();
  String? _sido;
  String? _sgg;

  /// 단계 이동 방향(앞으로면 오른쪽에서, 뒤로면 왼쪽에서 들어온다).
  bool _forward = true;

  void _go(VoidCallback f, {required bool forward}) => setState(() {
        _forward = forward;
        f();
      });

  Place _placeOf(Dong d) => Place(d.name, d.lat, d.lon, code: d.code, area: '${d.sido} ${d.sgg}');

  @override
  Widget build(BuildContext context) => FutureBuilder<DongIndex>(
        future: _index,
        builder: (context, snap) {
          final all = snap.data?.dongs.toList() ?? const <Dong>[];
          final List<String> labels;
          if (_sido == null) {
            labels = {for (final d in all) d.sido}.toList();
          } else if (_sgg == null) {
            labels = {for (final d in all) if (d.sido == _sido) d.sgg}.toList();
          } else {
            labels = const [];
          }
          final dongs = _sgg == null ? <Dong>[] : [for (final d in all) if (d.sido == _sido && d.sgg == _sgg) d];
          dongs.sort((a, b) => a.name.compareTo(b.name));

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.lg, AppSpace.xl, AppSpace.xl),
            children: [
              MaskReveal('어느 동네를 추가할까요?', style: AppText.headline),
              const SizedBox(height: AppSpace.md),
              // 자리는 늘 둔다. 처음 단계에서 이 줄이 끼어들면 아래 목록이 새로 만들어져 전환 애니메이션이 사라진다.
              if (_sido == null)
                const SizedBox.shrink()
              else
                PressScale(
                  onTap: () => _go(() => _sgg != null ? _sgg = null : _sido = null, forward: false),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                    child: Row(children: [
                      const Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.ink, semanticLabel: '뒤로'),
                      const SizedBox(width: 6),
                      Text([_sido!, ?_sgg].join(' '), style: AppText.label.copyWith(color: AppColors.ink, fontSize: 14)),
                    ]),
                  ),
                ),
              const SizedBox(height: AppSpace.sm),
              if (snap.hasError)
                Text('동네 목록을 불러오지 못했어요', style: AppText.caption)
              else if (!snap.hasData)
                const Align(alignment: Alignment.centerLeft, child: LinearSpinner(size: 20))
              else
                AnimatedSize(
                  duration: Motion.sheet,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topLeft,
                  child: AnimatedSwitcher(
                    duration: Motion.sheet,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
                    transitionBuilder: (child, a) {
                      // 들어오는 쪽은 진행 방향에서, 나가는 쪽은 반대로 살짝 밀려난다.
                      final incoming = child.key == ValueKey('$_sido/$_sgg');
                      final dx = (_forward == incoming) ? 0.08 : -0.08;
                      return FadeTransition(
                        opacity: a,
                        child: SlideTransition(position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(a), child: child),
                      );
                    },
                    child: Wrap(key: ValueKey('$_sido/$_sgg'), spacing: 6, runSpacing: 6, children: [
                      for (final l in labels)
                        _Chip(l, () => _go(() => _sido == null ? _sido = l : _sgg = l, forward: true)),
                      for (final d in dongs)
                        if (!widget.exclude.contains(_placeOf(d))) _Chip(d.name, () => Navigator.of(context).pop(_placeOf(d))),
                    ]),
                  ),
                ),
            ],
          );
        },
      );
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: AppText.label.copyWith(color: AppColors.ink, fontSize: 14)),
        ),
      );
}
