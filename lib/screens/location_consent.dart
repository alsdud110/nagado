import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/location.dart';
import '../theme/tokens.dart';
import '../ui/korean.dart';
import '../ui/motion.dart';

/// 위치정보 수집·이용 동의를 받는다. 동의하면 바로 위치를 잡아 지금 있는 동네 날씨를 보여 준다.
/// 바깥을 눌러 닫으면 기록하지 않는다(다음에 앱을 열 때 다시 묻는다). 동의했으면 true.
Future<bool> askLocationConsent(BuildContext context) async {
  final app = AppScope.read(context);
  final answer = await showAppPopup<bool>(context, (ctx) => const _ConsentBody());
  if (answer == null || !context.mounted) return false;
  await app.setLocationConsent(answer);
  if (!context.mounted) return answer;
  if (!answer) {
    showAppToast(context, '설정에서 언제든 켤 수 있어요');
    return false;
  }
  final r = await app.locateAndShow(force: true);
  if (!context.mounted) return true;
  switch (r) {
    case LocationOk():
      showAppToast(context, '지금 있는 동네 날씨를 보여 줄게요');
    case LocationFail(:final message):
      showAppSnack(context, message);
    case null:
      break;
  }
  return true;
}

class _ConsentBody extends StatelessWidget {
  const _ConsentBody();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(keepWords('지금 있는 동네 날씨를\n바로 볼까요?'), style: AppText.headline),
          const SizedBox(height: AppSpace.sm),
          Text(keepWords('앱을 열 때마다 지금 있는 동을 찾아서 그 점수를 첫 화면에 보여 줘요.'),
              style: AppText.body.copyWith(color: AppColors.inkSoft, fontSize: 14)),
          const SizedBox(height: AppSpace.lg),
          const ConsentRows(),
          const SizedBox(height: AppSpace.sm),
          Text(keepWords('동의하지 않아도 동네를 직접 골라 쓸 수 있어요. 설정에서 언제든 바꿀 수 있어요.'),
              style: AppText.caption.copyWith(fontSize: 12.5)),
          const SizedBox(height: AppSpace.lg),
          Row(children: [
            Expanded(
              child: TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('동의 안 함', style: AppText.label)),
            ),
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text('동의하고 사용', style: AppText.label.copyWith(color: AppColors.ink)),
              ),
            ),
          ]),
        ]),
      );
}

/// 위치정보 수집·이용 동의 항목 4줄. 동의 팝업과 온보딩 마지막 장이 같이 쓴다.
class ConsentRows extends StatelessWidget {
  const ConsentRows({super.key});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (k, v) in const [
            ('수집 항목', '기기의 위치'),
            ('이용 목적', '지금 있는 행정동을 찾아 그 날씨 보여 주기'),
            ('보관 방법', '위치는 이 기기 안에서 동으로 바꾸고 바로 버려요. 동 이름과 동 중심 좌표만 기기에 남아요.'),
            ('보관 기간', '동의를 철회하거나 앱을 지울 때까지'),
          ])
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 72, child: Text(k, style: AppText.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14))),
                Expanded(child: Text(keepWords(v), style: AppText.body.copyWith(fontSize: 14))),
              ]),
            ),
      ]);
}
