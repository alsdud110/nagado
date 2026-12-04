import 'package:flutter/material.dart';

import '../data/places.dart';
import '../theme/tokens.dart';
import '../ui/motion.dart';
import '../ui/text_anim.dart';
import '../ui/widgets.dart';

/// 지역 고르기 바텀시트. 고르면 그 [Place]를 돌려준다.
Future<Place?> pickPlace(BuildContext context, {List<Place> exclude = const []}) =>
    showAppSheet<Place>(context, (ctx) => _PickerSheet(exclude: exclude));

class _PickerSheet extends StatelessWidget {
  const _PickerSheet({required this.exclude});
  final List<Place> exclude;

  @override
  Widget build(BuildContext context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.lg, AppSpace.xl, AppSpace.xl),
        children: [
          MaskReveal('어디를 추가할까요?', style: AppText.headline),
          const SizedBox(height: AppSpace.lg),
          for (final entry in presetPlaces.entries) ...[
            Text(entry.key, style: AppText.label),
            const SizedBox(height: AppSpace.sm),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in entry.value)
                if (!exclude.contains(p))
                  PressScale(
                    onTap: () => Navigator.of(context).pop(p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(p.name, style: AppText.label.copyWith(color: AppColors.ink, fontSize: 14)),
                    ),
                  ),
            ]),
            const SizedBox(height: AppSpace.lg),
          ],
        ],
      );
}
