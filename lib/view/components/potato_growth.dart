import 'package:flutter/material.dart';
import 'package:trade_diary/designSystem/color.dart';
import 'package:trade_diary/designSystem/fontsize.dart';
import 'package:trade_diary/view/components/potato_speech_bubble.dart';

// 막대 끝에 다음 모습을 두어, 채울수록 보상에 가까워지는 것이 보이게 한다.
class GrowthBar extends StatelessWidget {
  const GrowthBar({
    super.key,
    required this.progress,
    this.nextLevel,
    this.onLight = false,
  });
  final double progress;
  final int? nextLevel;
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    final max = nextLevel == null;
    final reached = progress >= 1;
    final color = max ? potatoGold : DiaryColor.globalMainColor;
    final ink = onLight ? potatoInk : Colors.white;
    return SizedBox(
      height: 40,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: double.infinity,
                height: 12,
                child: ColoredBox(
                  color: ink.withValues(alpha: onLight ? 0.12 : 0.3),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress.clamp(0.04, 1.0),
                    child: ColoredBox(color: color),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: max
                    ? color
                    : reached || onLight
                    ? Colors.white
                    : const Color(0xFF6B5645),
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2.5),
              ),
              child: max
                  ? const Icon(
                      Icons.emoji_events_rounded,
                      color: Colors.white,
                      size: 20,
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.asset(
                          'assets/images/character/img-potato-${nextLevel}lv.png',
                          color: reached ? null : ink.withValues(alpha: 0.3),
                          excludeFromSemantics: true,
                        ),
                        if (!reached)
                          Text(
                            '?',
                            style: AppTextStyle.labelSemi.copyWith(color: ink),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
