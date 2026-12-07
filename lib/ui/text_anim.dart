import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'motion.dart';

/// 텍스트 애니메이션 10종. 텍스트가 바뀌면 다시 재생되도록 호출하는 쪽에서 key 를 텍스트로 준다.
///
/// 1. [CountUpText]   숫자가 올라가며 맞춰짐 — 점수
/// 2. [LineStagger]   한 줄씩 순서대로 — 제목·순서
/// 3. [TypewriterText] 한 글자씩 타이핑 — 질문 문구
/// 4. [WordRise]      단어가 차례로 떠오름 — 한 줄 안내
/// 5. [BlurInText]    흐림에서 선명하게 — 점수 등급
/// 6. [MaskReveal]    가려진 아래에서 밀려 올라옴 — 섹션 제목
/// 7. [PopText]       톡 커지며 등장 — 제일 좋은 시간
/// 8. [WaveText]      글자가 파도처럼 한 번 튐 — 앱 이름
/// 9. [ShimmerText]   빛이 지나가는 로딩 문구
/// 10. [RollText]     값이 바뀔 때 위로 굴러 바뀜 — 기온·미세먼지 값

/// 1. 숫자 카운트업.
class CountUpText extends StatelessWidget {
  const CountUpText({super.key, required this.value, required this.style, this.duration = const Duration(milliseconds: 900)});
  final int value;
  final TextStyle style;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text('${v.round()}', style: style.copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
      );
}

/// 공통: 지연 후 0→1 로 진행하는 컨트롤러.
mixin _DelayedPlay<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController c;
  Timer? _timer;
  Duration get playDuration;
  Duration get playDelay;

  @override
  void initState() {
    super.initState();
    c = AnimationController(vsync: this, duration: playDuration);
    _timer = Timer(playDelay, () {
      if (mounted) c.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    c.dispose();
    super.dispose();
  }
}

/// 2. 한 줄씩 순서대로 나타남(위로 살짝 올라오며 fade).
class LineStagger extends StatefulWidget {
  const LineStagger({super.key, required this.children, this.delay = Duration.zero, this.step = Motion.lineStep, this.crossAxisAlignment = CrossAxisAlignment.start});
  final List<Widget> children;
  final Duration delay;
  final Duration step;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  State<LineStagger> createState() => _LineStaggerState();
}

class _LineStaggerState extends State<LineStagger> with SingleTickerProviderStateMixin, _DelayedPlay {
  static const _each = Duration(milliseconds: 420);
  @override
  Duration get playDuration => _each + widget.step * (widget.children.length - 1);
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) {
    final total = playDuration.inMilliseconds;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.crossAxisAlignment,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Builder(builder: (_) {
            final start = widget.step.inMilliseconds * i / total;
            final end = (widget.step.inMilliseconds * i + _each.inMilliseconds) / total;
            final a = CurvedAnimation(parent: c, curve: Interval(start, end.clamp(0, 1), curve: Curves.easeOutCubic));
            return FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(a), child: widget.children[i]),
            );
          }),
      ],
    );
  }
}

/// 3. 타자기.
class TypewriterText extends StatefulWidget {
  const TypewriterText(this.text, {super.key, required this.style, this.delay = Duration.zero, this.perChar = const Duration(milliseconds: 55), this.textAlign});
  final String text;
  final TextStyle style;
  final Duration delay;
  final Duration perChar;
  final TextAlign? textAlign;

  @override
  State<TypewriterText> createState() => _TypewriterTextState();
}

class _TypewriterTextState extends State<TypewriterText> with SingleTickerProviderStateMixin, _DelayedPlay {
  @override
  Duration get playDuration => widget.perChar * widget.text.characters.length;
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) {
    final chars = widget.text.characters.toList();
    return AnimatedBuilder(
      animation: c,
      builder: (_, _) {
        final n = (chars.length * c.value).ceil();
        // 자리를 미리 잡아 두어 줄바꿈이 흔들리지 않게 한다.
        return Text.rich(
          TextSpan(children: [
            TextSpan(text: chars.take(n).join()),
            TextSpan(text: chars.skip(n).join(), style: const TextStyle(color: Colors.transparent)),
          ]),
          style: widget.style,
          textAlign: widget.textAlign,
        );
      },
    );
  }
}

/// 타자기 문구를 [interval]마다 다른 것으로 바꿔 다시 친다. 순서는 랜덤이고, 바로 앞 문구는 다시 나오지 않는다.
/// 첫 문구는 항상 [phrases]의 첫째다.
class RotatingTypewriter extends StatefulWidget {
  const RotatingTypewriter(this.phrases, {super.key, required this.style, this.interval = const Duration(seconds: 5)})
      : assert(phrases.length > 0);
  final List<String> phrases;
  final TextStyle style;
  final Duration interval;

  @override
  State<RotatingTypewriter> createState() => _RotatingTypewriterState();
}

class _RotatingTypewriterState extends State<RotatingTypewriter> {
  final _rand = Random();
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.phrases.length > 1) {
      _timer = Timer.periodic(widget.interval, (_) {
        var next = _rand.nextInt(widget.phrases.length - 1);
        if (next >= _i) next++; // 지금 문구는 건너뛴다.
        setState(() => _i = next);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.phrases[_i % widget.phrases.length]; // 목록이 바뀌어 짧아져도 안전하게.
    return TypewriterText(text, key: ValueKey(text), style: widget.style);
  }
}

/// 4. 단어가 차례로 떠오름.
class WordRise extends StatefulWidget {
  const WordRise(this.text, {super.key, required this.style, this.delay = Duration.zero, this.textAlign = TextAlign.center});
  final String text;
  final TextStyle style;
  final Duration delay;
  final TextAlign textAlign;

  @override
  State<WordRise> createState() => _WordRiseState();
}

class _WordRiseState extends State<WordRise> with SingleTickerProviderStateMixin, _DelayedPlay {
  late final words = widget.text.split(' ');
  static const _step = 70, _each = 380;
  @override
  Duration get playDuration => Duration(milliseconds: _each + _step * (words.length - 1));
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) {
    final total = playDuration.inMilliseconds;
    return Wrap(
      alignment: widget.textAlign == TextAlign.center ? WrapAlignment.center : WrapAlignment.start,
      children: [
        for (var i = 0; i < words.length; i++)
          AnimatedBuilder(
            animation: c,
            builder: (_, child) {
              final t = Interval(_step * i / total, ((_step * i + _each) / total).clamp(0, 1), curve: Curves.easeOutBack).transform(c.value);
              return Opacity(opacity: t.clamp(0, 1), child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child));
            },
            child: Text(i == words.length - 1 ? words[i] : '${words[i]} ', style: widget.style),
          ),
      ],
    );
  }
}

/// 5. 흐림에서 선명하게.
class BlurInText extends StatefulWidget {
  const BlurInText(this.text, {super.key, required this.style, this.delay = Duration.zero});
  final String text;
  final TextStyle style;
  final Duration delay;

  @override
  State<BlurInText> createState() => _BlurInTextState();
}

class _BlurInTextState extends State<BlurInText> with SingleTickerProviderStateMixin, _DelayedPlay {
  @override
  Duration get playDuration => const Duration(milliseconds: 560);
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, child) {
          final t = Curves.easeOut.transform(c.value);
          final sigma = (1 - t) * 8;
          return Opacity(
            opacity: t,
            child: sigma < 0.05 ? child : ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma), child: child),
          );
        },
        child: Text(widget.text, style: widget.style),
      );
}

/// 6. 가려진 아래에서 밀려 올라옴.
class MaskReveal extends StatefulWidget {
  const MaskReveal(this.text, {super.key, required this.style, this.delay = Duration.zero});
  final String text;
  final TextStyle style;
  final Duration delay;

  @override
  State<MaskReveal> createState() => _MaskRevealState();
}

class _MaskRevealState extends State<MaskReveal> with SingleTickerProviderStateMixin, _DelayedPlay {
  @override
  Duration get playDuration => const Duration(milliseconds: 520);
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 1.05), end: Offset.zero).animate(CurvedAnimation(parent: c, curve: Curves.easeOutQuart)),
          child: Text(widget.text, style: widget.style),
        ),
      );
}

/// 7. 톡 커지며 등장.
class PopText extends StatefulWidget {
  const PopText({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<PopText> createState() => _PopTextState();
}

class _PopTextState extends State<PopText> with SingleTickerProviderStateMixin, _DelayedPlay {
  @override
  Duration get playDuration => const Duration(milliseconds: 620);
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: CurvedAnimation(parent: c, curve: Curves.elasticOut),
        child: FadeTransition(opacity: CurvedAnimation(parent: c, curve: const Interval(0, 0.3)), child: widget.child),
      );
}

/// 8. 글자가 파도처럼 한 번 튐.
class WaveText extends StatefulWidget {
  const WaveText(this.text, {super.key, required this.style, this.delay = Duration.zero});
  final String text;
  final TextStyle style;
  final Duration delay;

  @override
  State<WaveText> createState() => _WaveTextState();
}

class _WaveTextState extends State<WaveText> with SingleTickerProviderStateMixin, _DelayedPlay {
  late final chars = widget.text.characters.toList();
  static const _step = 60, _each = 520;
  @override
  Duration get playDuration => Duration(milliseconds: _each + _step * (chars.length - 1));
  @override
  Duration get playDelay => widget.delay;

  @override
  Widget build(BuildContext context) {
    final total = playDuration.inMilliseconds;
    final lift = (widget.style.fontSize ?? 20) * 0.45;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < chars.length; i++)
          AnimatedBuilder(
            animation: c,
            builder: (_, child) {
              final t = Interval(_step * i / total, ((_step * i + _each) / total).clamp(0, 1)).transform(c.value);
              final y = -lift * (t < 0.5 ? Curves.easeOut.transform(t * 2) : 1 - Curves.bounceOut.transform((t - 0.5) * 2));
              return Opacity(opacity: (t * 3).clamp(0, 1), child: Transform.translate(offset: Offset(0, y), child: child));
            },
            child: Text(chars[i], style: widget.style),
          ),
      ],
    );
  }
}

/// 9. 빛이 지나가는 로딩 문구(linear 반복).
class ShimmerText extends StatefulWidget {
  const ShimmerText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  State<ShimmerText> createState() => _ShimmerTextState();
}

class _ShimmerTextState extends State<ShimmerText> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style.color ?? Colors.black;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) {
          final x = -1.0 + 3.0 * _c.value;
          return LinearGradient(
            begin: Alignment(x - 1, 0),
            end: Alignment(x + 1, 0),
            colors: [base.withValues(alpha: 0.35), base, base.withValues(alpha: 0.35)],
            stops: const [0.3, 0.5, 0.7],
          ).createShader(r);
        },
        child: child,
      ),
      child: Text(widget.text, style: widget.style),
    );
  }
}

/// 10. 값이 바뀔 때 위로 굴러 바뀜.
class RollText extends StatelessWidget {
  const RollText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) {
            final incoming = child.key == ValueKey(text);
            final offset = Tween(begin: Offset(0, incoming ? 1 : -1), end: Offset.zero).animate(anim);
            return SlideTransition(position: offset, child: FadeTransition(opacity: anim, child: child));
          },
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerRight, children: [...prev, ?cur]),
          child: Text(text, key: ValueKey(text), style: style),
        ),
      );
}
