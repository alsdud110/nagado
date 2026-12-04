import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion.dart';

/// 점수 미터: 그리드 폭 전체를 가로지르는 가는 선. 0→점수까지 차오른다.
class ScoreMeter extends StatelessWidget {
  const ScoreMeter({super.key, required this.score, this.color = AppColors.ink, this.track = AppColors.rule});
  final int score;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 6,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: score / 100),
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => CustomPaint(painter: _MeterPainter(v, color, track), size: Size.infinite),
        ),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.v, this.color, this.track);
  final double v;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = track..strokeWidth = 2);
    if (v > 0) {
      canvas.drawLine(Offset(0, y), Offset(size.width * v, y), Paint()..color = color..strokeWidth = size.height);
    }
    // 25·50·75 눈금
    final tick = Paint()..color = track..strokeWidth = 1;
    for (final f in const [0.25, 0.5, 0.75]) {
      canvas.drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), tick);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => o.v != v || o.color != color;
}

/// 시간대별 점수 막대. 색은 잉크 하나, 점수는 높이로만 말한다.
class HourlyBars extends StatelessWidget {
  const HourlyBars({
    super.key,
    required this.hours,
    required this.scores,
    required this.nowIndex,
    this.bestFrom,
    this.onTap,
    this.height = 96,
    this.showLabels = true,
  });

  final List<int> hours;
  final List<int> scores;
  final int nowIndex;

  /// 제일 좋은 2시간의 첫 인덱스.
  final int? bestFrom;
  final ValueChanged<int>? onTap;
  final double height;
  final bool showLabels;

  bool _isBest(int i) => bestFrom != null && (i == bestFrom || i == bestFrom! + 1);

  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < scores.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap == null ? null : () => onTap!(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: math.max(0.06, scores[i] / 100)),
                        duration: Duration(milliseconds: 500 + i * 30),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => Container(
                          height: height * v,
                          color: _isBest(i)
                              ? AppColors.ink
                              : AppColors.ink.withValues(alpha: i < nowIndex ? 0.10 : (i == nowIndex ? 0.55 : 0.24)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        Container(height: 1, color: AppColors.ink),
        if (showLabels) ...[
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < hours.length; i++)
              Expanded(
                child: Text(
                  i == nowIndex ? '●' : (hours[i] % 3 == 0 ? '${hours[i]}' : ''),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: AppText.caption.copyWith(
                    fontFamily: AppText.numberFamily,
                    fontSize: i == nowIndex ? 8 : 11,
                    color: i == nowIndex ? AppColors.ink : AppColors.inkSoft,
                  ),
                ),
              ),
          ]),
        ],
      ]);
}

/// 섹션 머리: 가는 선 + 왼쪽 라벨 + 오른쪽 보조값.
class SectionHead extends StatelessWidget {
  const SectionHead({super.key, required this.label, this.trailing});
  final Widget label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(children: [
        Container(height: 1, color: AppColors.rule),
        const SizedBox(height: AppSpace.md),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: label)),
          ?trailing,
        ]),
      ]);
}

/// 누르면 살짝 눌리는 영역.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(scale: _down ? 0.97 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onTap, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => PressScale(
        onTap: busy ? null : onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
          decoration: BoxDecoration(color: onTap == null ? AppColors.inkFaint : AppColors.ink, borderRadius: BorderRadius.circular(4)),
          child: Row(children: [
            Expanded(child: Text(label, style: AppText.headline.copyWith(color: Colors.white, fontSize: 17))),
            if (busy) const LinearSpinner(color: Colors.white, size: 20) else const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
          ]),
        ),
      );
}

/// 선택 칩(외곽선 → 선택 시 잉크로 채움).
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX({super.key, required this.label, required this.on, required this.onTap, this.dashed = false});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final bool dashed;

  @override
  Widget build(BuildContext context) => PressScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? AppColors.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: on ? AppColors.ink : (dashed ? AppColors.inkFaint : AppColors.line), width: 1.2),
          ),
          child: Text(label, style: AppText.label.copyWith(color: on ? Colors.white : AppColors.ink, fontSize: 14)),
        ),
      );
}
