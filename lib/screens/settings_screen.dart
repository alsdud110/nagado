import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/sample_data.dart';
import '../theme/tokens.dart';
import '../ui/korean.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/widgets.dart';
import 'location_consent.dart';

/// 설정: 민감도, 알림, 데이터 출처, 예시 날씨 바꾸기.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.sensitivity;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.xl, AppSpace.xl, 120),
        children: [
          LineStagger(children: [Text('설정', style: AppText.title)]),
          const SizedBox(height: AppSpace.xl),
          const _Section('더 민감한 항목'),
          _Group(children: [
            _SwitchRow('미세먼지', '감점을 1.4배로 계산해요', s.dust, (v) => app.setSensitivity(s.copyWith(dust: v))),
            _SwitchRow('더위', '감점을 1.4배로 계산해요', s.heat, (v) => app.setSensitivity(s.copyWith(heat: v))),
            _SwitchRow('추위', '감점을 1.4배로 계산해요', s.cold, (v) => app.setSensitivity(s.copyWith(cold: v))),
            _SwitchRow('꽃가루', '감점을 1.4배로 계산해요', s.pollen, (v) => app.setSensitivity(s.copyWith(pollen: v))),
          ]),
          const SizedBox(height: AppSpace.xl),
          const _Section('위치'),
          _Group(children: [
            _SwitchRow(
              '현재 위치 사용',
              app.locationConsent == true && app.locationConsentAt != null
                  ? '${_ymd(app.locationConsentAt!)} 동의 · 앱을 열 때마다 동네를 찾아요'
                  : '꺼져 있어요 · 동네를 직접 골라 써요',
              app.locationConsent == true,
              (v) async {
                if (v) {
                  await askLocationConsent(context);
                  return;
                }
                final ok = await app.setLocationConsent(false);
                if (context.mounted) {
                  showAppSnack(context, ok ? '위치 사용을 끄고 저장된 위치를 지웠어요' : '다른 동네를 먼저 추가해 주세요');
                }
              },
            ),
          ]),
          const SizedBox(height: AppSpace.xl),
          const _Section('알림'),
          _Group(children: [
            _SwitchRow('아침 점수 알림', '매일 ${_hhmm(app.morningAlertMinutes)}', app.morningAlert, (v) async {
              if (!await app.setMorningAlert(v) && context.mounted) showAppSnack(context, _noPermission);
            }),
            _TapRow('알림 시간', _hhmm(app.morningAlertMinutes), () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: app.morningAlertMinutes ~/ 60, minute: app.morningAlertMinutes % 60),
              );
              if (t != null) {
                final ok = await app.setMorningAlert(true, t.hour * 60 + t.minute);
                if (context.mounted) showAppToast(context, ok ? '매일 ${_hhmm(t.hour * 60 + t.minute)}에 알려 줄게요' : _noPermission);
              }
            }),
            _SwitchRow('비 오기 전 알림', '3시간 안에 비가 오면 1시간 전에 알려요', app.rainAlert, (v) async {
              if (!await app.setRainAlert(v) && context.mounted) showAppSnack(context, _noPermission);
            }),
          ]),
          const SizedBox(height: AppSpace.xl),
          const _Section('정보'),
          _Group(children: [
            _TapRow('점수 계산 방법', '', () => _showFormula(context)),
            _TapRow('데이터 출처', '', () => _showSources(context)),
            _TapRow('개인정보 처리방침', '', () => _openPrivacy(context)),
            if (!app.isLive) _TapRow('예시 날씨 바꾸기', app.scenario.label, () => _pickScenario(context)),
            _TapRow('처음 안내 다시 보기', '', () => app.resetOnboarding()),
          ]),
          const SizedBox(height: AppSpace.xl),
          Text('나가도 돼? 1.0.0', style: AppText.caption),
        ],
      ),
    );
  }

  static String _ymd(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  static final _privacyUrl = Uri.parse('https://alsdud110.github.io/nagado/privacy/');

  /// 브라우저로 연다. 못 열면 주소를 알려 준다.
  Future<void> _openPrivacy(BuildContext context) async {
    var ok = false;
    try {
      ok = await launchUrl(_privacyUrl, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('open privacy failed: $e');
    }
    if (!ok && context.mounted) showAppSnack(context, '브라우저에서 alsdud110.github.io/nagado/privacy 를 열어 주세요');
  }

  static const _noPermission = '알림 권한이 꺼져 있어요. 휴대폰 설정에서 켜 주세요';

  static String _hhmm(int m) {
    final h = m ~/ 60, mm = m % 60;
    return '${h < 12 ? '오전' : '오후'} ${h % 12 == 0 ? 12 : h % 12}:${mm.toString().padLeft(2, '0')}';
  }

  void _showFormula(BuildContext context) => showAppSheet<void>(context, (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.lg, AppSpace.xl, AppSpace.xl),
        children: [
          MaskReveal('100점에서 이렇게 빼요', style: AppText.headline),
          const SizedBox(height: AppSpace.lg),
          LineStagger(children: [
            for (final (k, v) in const [
              ('비·눈', '지금 오면 −50 · 강수확률 60% 이상 −30, 30% 이상 −12'),
              ('기온', '15~24℃는 0점 · 추우면 체감온도 1℃당 −2, 최대 −50 · 더우면 1℃당 −5, 최대 −55'),
              ('미세먼지', '미세·초미세 중 나쁜 쪽 · 보통 −5 · 나쁨 −25 · 매우나쁨 −45'),
              ('바람', '9m/s 이상 −15 · 14m/s 이상 −30'),
              ('자외선', '높음 −5 · 매우높음 −10 · 위험 −15'),
              ('꽃가루', '높음 −10 · 매우높음 −18'),
              ('습도', '25℃ 이상에서 습도 85% 이상이면 −8'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 72, child: Text(k, style: AppText.body.copyWith(fontWeight: FontWeight.w700))),
                  Expanded(child: Text(keepWords(v), style: AppText.body.copyWith(color: AppColors.inkSoft, fontSize: 14))),
                ]),
              ),
          ]),
        ],
      ));

  void _showSources(BuildContext context) => showAppPopup<void>(context, (ctx) => Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('데이터 출처', style: AppText.headline),
          const SizedBox(height: AppSpace.md),
          LineStagger(children: [
            for (final t in const [
              '기상청 단기예보 · 생활기상지수 · 꽃가루농도위험지수',
              '한국환경공단 에어코리아 대기오염정보',
              '한국천문연구원 출몰시각 정보',
              '행정동 경계: 통계청 SGIS(공공누리 1유형) 가공 vuski/admdongkor, CC BY 4.0',
            ])
              Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(keepWords('· $t'), style: AppText.body.copyWith(fontSize: 14))),
          ]),
          const SizedBox(height: AppSpace.md),
          Text(keepWords('공공데이터포털(data.go.kr)을 통해 받아요. 예보라서 실제와 다를 수 있어요.'), style: AppText.caption.copyWith(fontSize: 12.5)),
          const SizedBox(height: AppSpace.lg),
          SizedBox(width: double.infinity, child: TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text('확인', style: AppText.label.copyWith(color: AppColors.ink)))),
        ]),
      ));

  Future<void> _pickScenario(BuildContext context) async {
    final app = AppScope.read(context);
    final s = await showAppSheet<SampleScenario>(context, (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.lg, AppSpace.xl, AppSpace.xl),
          children: [
            MaskReveal('예시 날씨', style: AppText.headline),
            const SizedBox(height: 4),
            Text(keepWords('서버에 연결하지 않았을 때 쓰는 예시예요'), style: AppText.caption.copyWith(fontSize: 13)),
            const SizedBox(height: AppSpace.md),
            LineStagger(children: [
              for (final sc in SampleScenario.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(sc.label, style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
                  trailing: sc == app.scenario ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.of(ctx).pop(sc),
                ),
            ]),
          ],
        ));
    if (s != null) {
      await app.setScenario(s);
      if (context.mounted) showAppSnack(context, '예시 날씨를 "${s.label}" 상황으로 바꿨어요');
    }
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: MaskReveal(text, style: AppText.label),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.line))),
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.line),
            children[i],
          ],
        ]),
      );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow(this.title, this.sub, this.value, this.onChanged);
  final String title;
  final String sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
              Text(keepWords(sub), style: AppText.caption.copyWith(fontSize: 12.5)),
            ]),
          ),
          Switch(value: value, onChanged: onChanged),
        ]),
      );
}

class _TapRow extends StatelessWidget {
  const _TapRow(this.title, this.value, this.onTap);
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressScale(
        onTap: onTap,
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(children: [
            Expanded(child: Text(title, style: AppText.body.copyWith(fontWeight: FontWeight.w700))),
            if (value.isNotEmpty) Text(value, style: AppText.body.copyWith(color: AppColors.inkSoft, fontSize: 14)),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.inkFaint),
          ]),
        ),
      );
}
