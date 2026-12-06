import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/tokens.dart';
import 'korean.dart';

/// 모션 규칙 한 곳에 모음.
///
/// - 스낵바: 아래에서 슬라이드 인. 들어올 땐 easeOut, 나갈 땐 easeIn. 아주 짧게.
/// - 토스트: 제자리에서 fade 로 나타났다 사라짐. 아주 짧게.
/// - 팝업: scale in + easeOut (살짝 커지면서 등장).
/// - 바텀시트: 아래에서 슬라이드 인, 뒤 배경은 fade 로 어두워짐.
/// - 좋아요(즐겨찾기): scale 에 spring.
/// - 로딩: linear 로 일정하게 회전.
/// - 제목·순서: 한 줄씩 순서대로 (text_anim.dart 의 LineStagger).
abstract final class Motion {
  static const snackIn = Duration(milliseconds: 220);
  static const snackOut = Duration(milliseconds: 160);
  static const snackHold = Duration(milliseconds: 1300);
  static const toastFade = Duration(milliseconds: 140);
  static const toastHold = Duration(milliseconds: 1000);
  static const popup = Duration(milliseconds: 240);
  static const sheet = Duration(milliseconds: 300);
  static const lineStep = Duration(milliseconds: 90);
}

/// 스낵바·토스트가 뜨는 높이: 탭 바(62 + 아래 여백) 바로 위.
const _aboveTabBar = 84.0;

OverlayEntry? _snackEntry;
OverlayEntry? _toastEntry;

/// 아래에서 올라왔다 짧게 사라지는 스낵바.
void showAppSnack(BuildContext context, String message) {
  _snackEntry?.remove();
  _snackEntry = null;
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry entry;
  // 부른 쪽 context 는 쓰지 않는다. 지운 동네 행처럼 곧 사라질 수 있다.
  entry = OverlayEntry(builder: (oc) => _TimedOverlay(
        inDuration: Motion.snackIn,
        outDuration: Motion.snackOut,
        hold: Motion.snackHold,
        onDone: () {
          entry.remove();
          if (_snackEntry == entry) _snackEntry = null;
        },
        builder: (anim) {
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeOut, reverseCurve: Curves.easeIn);
          return Positioned(
            left: AppSpace.lg,
            right: AppSpace.lg,
            bottom: MediaQuery.paddingOf(oc).bottom + _aboveTabBar,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 1.6), end: Offset.zero).animate(curved),
              child: _Pill(message: message, dark: true),
            ),
          );
        },
      ));
  _snackEntry = entry;
  overlay.insert(entry);
}

/// 탭 바 바로 위 제자리에서 fade 로 나타났다 사라지는 토스트.
void showAppToast(BuildContext context, String message) {
  _toastEntry?.remove();
  _toastEntry = null;
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (oc) => _TimedOverlay(
        inDuration: Motion.toastFade,
        outDuration: Motion.toastFade,
        hold: Motion.toastHold,
        onDone: () {
          entry.remove();
          if (_toastEntry == entry) _toastEntry = null;
        },
        builder: (anim) => Positioned(
          left: AppSpace.lg,
          right: AppSpace.lg,
          bottom: MediaQuery.paddingOf(oc).bottom + _aboveTabBar,
          child: IgnorePointer(child: FadeTransition(opacity: anim, child: _Pill(message: message, dark: false))),
        ),
      ));
  _toastEntry = entry;
  overlay.insert(entry);
}

class _Pill extends StatelessWidget {
  const _Pill({required this.message, required this.dark});
  final String message;
  final bool dark;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: dark ? AppColors.ink : Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: dark ? null : Border.all(color: AppColors.ink, width: 1.2),
            ),
            child: Text(keepWords(message), style: AppText.label.copyWith(color: dark ? Colors.white : AppColors.ink, fontSize: 14)),
          ),
        ),
      );
}

class _TimedOverlay extends StatefulWidget {
  const _TimedOverlay({required this.inDuration, required this.outDuration, required this.hold, required this.onDone, required this.builder});
  final Duration inDuration, outDuration, hold;
  final VoidCallback onDone;
  final Widget Function(Animation<double>) builder;

  @override
  State<_TimedOverlay> createState() => _TimedOverlayState();
}

class _TimedOverlayState extends State<_TimedOverlay> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.inDuration, reverseDuration: widget.outDuration);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _t = Timer(widget.inDuration + widget.hold, () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [widget.builder(_c)]);
}

/// 살짝 커지면서 나오는 팝업(scale in + easeOut).
Future<T?> showAppPopup<T>(BuildContext context, WidgetBuilder builder) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: const Color(0x66000000),
      transitionDuration: Motion.popup,
      pageBuilder: (ctx, _, _) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xl),
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: builder(ctx),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, anim, _, child) {
        final c = CurvedAnimation(parent: anim, curve: Curves.easeOut, reverseCurve: Curves.easeIn);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 0.88, end: 1.0).animate(c), child: child),
        );
      },
    );

/// 아래에서 올라오는 바텀시트. 뒤 배경은 fade 로 어두워진다.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: const Color(0x73000000), // showGeneralDialog 가 배경을 애니메이션 값으로 fade 시킨다
      transitionDuration: Motion.sheet,
      pageBuilder: (ctx, _, _) => Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 10),
                Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(4))),
                Flexible(child: builder(ctx)),
              ]),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, anim, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
        child: child,
      ),
    );

/// 실시간 표시 초록 점. 퍼져 나가는 고리와 함께 계속 깜빡인다.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 8});
  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox.square(
      dimension: s * 2.2,
      child: AnimatedBuilder(
        animation: c,
        builder: (_, _) {
          final t = Curves.easeOut.transform(c.value);
          // 점 자체도 밝아졌다 흐려졌다(깜빡), 고리는 퍼지며 사라진다.
          final blink = 0.35 + 0.65 * (0.5 + 0.5 * math.cos(c.value * 2 * math.pi));
          return Stack(alignment: Alignment.center, children: [
            Container(
              width: s * (1 + 1.2 * t),
              height: s * (1 + 1.2 * t),
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.live.withValues(alpha: 0.4 * (1 - t))),
            ),
            Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.live.withValues(alpha: blink))),
          ]);
        },
      ),
    );
  }
}

/// 값이 true 가 될 때 톡 튀는 스프링 스케일.
class SpringPop extends StatefulWidget {
  const SpringPop({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<SpringPop> createState() => _SpringPopState();
}

class _SpringPopState extends State<SpringPop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this, value: 0);
  static const _spring = SpringDescription(mass: 1, stiffness: 520, damping: 11);

  @override
  void didUpdateWidget(SpringPop old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _c.animateWith(SpringSimulation(_spring, 0, 0, 14));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: 1 + _c.value * 0.5, child: child),
        child: widget.child,
      );
}

/// 일정한 속도(linear)로 계속 도는 로딩.
class LinearSpinner extends StatefulWidget {
  const LinearSpinner({super.key, this.size = 22, this.color = AppColors.ink});
  final double size;
  final Color color;

  @override
  State<LinearSpinner> createState() => _LinearSpinnerState();
}

class _LinearSpinnerState extends State<LinearSpinner> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c, // 기본 커브가 linear
        child: SizedBox.square(dimension: widget.size, child: CustomPaint(painter: _ArcPainter(widget.color))),
      );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final w = size.width * 0.13;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r.deflate(w / 2), 0, 6.283, false, p..color = color.withValues(alpha: 0.15));
    canvas.drawArc(r.deflate(w / 2), -1.57, 1.9, false, p..color = color);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}
