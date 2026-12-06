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

/// 시간대별 점수 선 그래프. 색은 잉크 하나, 점수는 높이로만 말한다. 누른 위치의 시간을 [onTap]으로.
class HourlyChart extends StatelessWidget {
  const HourlyChart({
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

  @override
  Widget build(BuildContext context) => Column(children: [
        LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTap == null || scores.isEmpty
                ? null
                : (d) => onTap!((d.localPosition.dx / box.maxWidth * scores.length).floor().clamp(0, scores.length - 1)),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, t, _) => CustomPaint(
                size: Size(box.maxWidth, height),
                painter: _HourlyPainter(scores: scores, nowIndex: nowIndex, bestFrom: bestFrom, progress: t),
              ),
            ),
          ),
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

/// 시간대별 점수 선 + 아래 면. 지난 시간은 흐리게, 추천 2시간은 진한 면, 지금은 점.
class _HourlyPainter extends CustomPainter {
  _HourlyPainter({required this.scores, required this.nowIndex, required this.bestFrom, required this.progress});
  final List<int> scores;
  final int nowIndex;
  final int? bestFrom;

  /// 0→1: 왼쪽부터 그려지며 선이 위로 차오른다.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final n = scores.length;
    if (n == 0) return;
    final w = size.width / n;
    final top = 6.0; // 점·선 두께가 잘리지 않게
    // 하루 점수가 좁은 범위(예: 70~84)에 모이면 0~100 축에선 선이 평평하다 → 바닥을 최저점 20 아래(10 단위)로 올린다.
    final lo = ((scores.reduce((a, b) => a < b ? a : b) - 20) ~/ 10 * 10).clamp(0, 60).toDouble();
    Offset pt(int i) => Offset(w * (i + 0.5), top + (size.height - top) * (1 - ((scores[i] - lo) / (100 - lo) * progress).clamp(0.0, 1.0)));

    // 이웃 점의 중간을 지나는 부드러운 곡선(값을 넘어 튀지 않는다).
    final line = Path()..moveTo(0, pt(0).dy)..lineTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      final a = pt(i - 1), b = pt(i);
      final mx = (a.dx + b.dx) / 2;
      line.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    line.lineTo(size.width, pt(n - 1).dy);
    final area = Path.from(line)..lineTo(size.width, size.height)..lineTo(0, size.height)..close();

    final nowX = w * nowIndex.clamp(0, n - 1);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));

    canvas.drawPath(area, Paint()..color = AppColors.ink.withValues(alpha: 0.06));
    if (bestFrom != null) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(w * bestFrom!, 0, w * 2, size.height));
      canvas.drawPath(area, Paint()..color = AppColors.ink.withValues(alpha: 0.22));
      canvas.restore();
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, nowX, size.height));
    canvas.drawPath(line, stroke..color = AppColors.ink.withValues(alpha: 0.28));
    canvas.restore();
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(nowX, 0, size.width - nowX, size.height));
    canvas.drawPath(line, stroke..color = AppColors.ink);
    canvas.restore();

    canvas.restore();

    if (nowIndex >= 0 && nowIndex < n && progress > 0.6) {
      final p = pt(nowIndex);
      canvas.drawCircle(p, 5.5, Paint()..color = AppColors.paper);
      canvas.drawCircle(p, 4, Paint()..color = AppColors.ink);
    }
  }

  @override
  bool shouldRepaint(_HourlyPainter old) =>
      old.progress != progress || old.scores != scores || old.nowIndex != nowIndex || old.bestFrom != bestFrom;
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
