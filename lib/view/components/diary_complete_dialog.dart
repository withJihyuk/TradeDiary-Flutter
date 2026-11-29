import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trade_diary/designSystem/color.dart';
import 'package:trade_diary/designSystem/fontsize.dart';
import 'package:trade_diary/service/notification_service.dart';
import 'package:trade_diary/util/level.dart';
import 'package:trade_diary/view/components/button.dart';
import 'package:trade_diary/view/components/potato_growth.dart';
import 'package:trade_diary/view/components/potato_speech_bubble.dart';

class DiaryCompleteDialog extends StatefulWidget {
  const DiaryCompleteDialog({super.key, required this.emotion, this.expBefore});
  final String emotion;
  final int? expBefore;

  @override
  State<DiaryCompleteDialog> createState() => _DiaryCompleteDialogState();
}

class _DiaryCompleteDialogState extends State<DiaryCompleteDialog>
    with TickerProviderStateMixin {
  static const _setupOfferedKey = 'has_offered_setup';
  static const _sheet = Color(0xFFFFF7EC);
  late final _twinkle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat();
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..forward();
  bool _offerSetup = false;
  bool _askingSetup = false;
  bool _widgetHint = false;

  @override
  void initState() {
    super.initState();
    _loadSetupOffer();
  }

  @override
  void dispose() {
    _twinkle.dispose();
    _reveal.dispose();
    super.dispose();
  }

  Future<void> _loadSetupOffer() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_setupOfferedKey) == true) return;
    await prefs.setBool(_setupOfferedKey, true);
    if (await NotificationService().isNotificationEnabled()) return;
    if (mounted) setState(() => _offerSetup = true);
  }

  Future<void> _enableNotification() async {
    final messenger = ScaffoldMessenger.of(context);
    final enabled = await NotificationService().setNotificationEnabled(true);
    if (!enabled) {
      messenger.showSnackBar(
        const SnackBar(content: Text('알림 권한이 꺼져 있어요. 설정에서 허용하면 알림을 받을 수 있어요')),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addWidget() async {
    if (Platform.isAndroid) {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: 'com.jihyuk.potatodiary.PotatoDiaryWidget',
      );
    } else {
      setState(() => _widgetHint = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final levels = LevelSystem();
    final expBefore = widget.expBefore;
    final exp = expBefore == null ? null : expBefore + 1;
    final levelBefore = expBefore == null ? 1 : levels.getLevel(expBefore);
    final level = exp == null ? 1 : levels.getLevel(exp);
    final grew = level > levelBefore;
    final remaining = exp == null ? null : levels.getRemainingExp(exp);
    final target = expBefore == null ? 0 : levels.expToNextLevel(expBefore);
    final earnedBefore = expBefore == null ? 0 : levels.getEarnedExp(expBefore);
    String stage(int level) =>
        'assets/images/character/img-potato-${level}lv.png';

    return Material(
      color: potatoSoil,
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    DiaryColor.backgroundColor,
                    Color.lerp(DiaryColor.backgroundColor, Colors.white, 0.4)!,
                  ],
                ),
              ),
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  if (grew)
                    Positioned.fill(
                      child: CustomPaint(painter: _RaysPainter(_twinkle)),
                    ),
                  Positioned.fill(
                    child: CustomPaint(painter: _SparklePainter(_twinkle)),
                  ),
                  Positioned(
                    top: 0,
                    left: 24.w,
                    right: 24.w,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: EdgeInsets.only(top: 56.h),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, -0.4),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: _askingSetup
                              ? _buildWidgetCard()
                              : Text(
                                  grew
                                      ? 'LV.$level 감자로\n자랐어요!'
                                      : '감자가 오늘도\n한 뼘 자랐어요',
                                  key: const ValueKey('title'),
                                  textAlign: TextAlign.center,
                                  style: AppTextStyle.h2Semi.copyWith(
                                    color: const Color(0xFF2F4F7F),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 44.h,
                    child: const ColoredBox(color: potatoSoil),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_askingSetup)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 48.w),
                          child: PotatoSpeechBubble(
                            text: '내일도 이야기 듣고 싶어\n저녁에 불러도 될까?',
                            sticker: widget.emotion,
                          ),
                        ),
                      Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          if (grew)
                            FadeTransition(
                              opacity: ReverseAnimation(
                                CurvedAnimation(
                                  parent: _reveal,
                                  curve: const Interval(0.25, 0.4),
                                ),
                              ),
                              child: Image.asset(
                                stage(levelBefore),
                                height: 200.h,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ScaleTransition(
                            alignment: Alignment.bottomCenter,
                            scale: CurvedAnimation(
                              parent: _reveal,
                              curve: Interval(
                                grew ? 0.35 : 0,
                                1,
                                curve: Curves.elasticOut,
                              ),
                            ),
                            child: Image.asset(
                              stage(level),
                              height: 200.h,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: _sheet,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(24.w, 22.h, 24.w, 12.h),
                child: _askingSetup
                    ? _buildSetup()
                    : _buildReward(
                        grew: grew,
                        level: level,
                        remaining: remaining,
                        earnedBefore: earnedBefore,
                        target: target,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String left, String right) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(left, style: AppTextStyle.labelSemi.copyWith(color: potatoInk)),
        Text(
          right,
          style: AppTextStyle.labelSemi.copyWith(
            color: DiaryColor.globalMainColor,
          ),
        ),
      ],
    );
  }

  Widget _buildReward({
    required bool grew,
    required int level,
    required int? remaining,
    required int earnedBefore,
    required int target,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (remaining != null) ...[
          _label(
            grew ? 'LV.$level 달성!' : '감자의 다음 모습',
            remaining == 0
                ? '끝까지 키워냈어요'
                : grew
                ? '다음 모습까지 $remaining편'
                : remaining == 1
                ? '딱 한 편 남았어요!'
                : '$remaining편 남았어요',
          ),
          SizedBox(height: 4.h),
          AnimatedBuilder(
            animation: _reveal,
            builder: (context, _) => GrowthBar(
              onLight: true,
              nextLevel: target == 0 ? null : (grew ? level : level + 1),
              progress: target == 0
                  ? 1
                  : (earnedBefore +
                            Curves.easeOut.transform(
                              (_reveal.value * 2.5).clamp(0, 1),
                            )) /
                        target,
            ),
          ),
        ],
        SizedBox(height: 18.h),
        DiaryButton(
          text: _offerSetup ? '다음' : '감자 보러 가기',
          onPressed: _offerSetup
              ? () => setState(() => _askingSetup = true)
              : () => Navigator.pop(context),
        ),
      ],
    );
  }

  Widget _buildSetup() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DiaryButton(text: '응, 불러줘', onPressed: _enableNotification),
        SizedBox(height: 4.h),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: potatoInk,
            minimumSize: const Size(double.infinity, 44),
            textStyle: AppTextStyle.labelSemi,
          ),
          child: const Text('괜찮아, 내가 올게'),
        ),
      ],
    );
  }

  Widget _buildWidgetCard() {
    return Material(
      color: Colors.white,
      elevation: 4,
      shadowColor: const Color(0x553B7FA3),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _addWidget,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: DiaryColor.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Image.asset(
                  'assets/images/character/img-potato-7lv.png',
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '홈 화면에서도 감자 만나기',
                      style: AppTextStyle.labelSemi.copyWith(color: potatoInk),
                    ),
                    Text(
                      _widgetHint
                          ? '홈 화면 길게 누르기 > + 버튼 > "감자일기" 검색'
                          : '위젯으로 자라는 모습을 매일 볼 수 있어요',
                      style: AppTextStyle.labelRegular.copyWith(
                        fontSize: 12,
                        color: potatoInk.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_widgetHint)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: DiaryColor.globalMainColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    '추가',
                    style: AppTextStyle.labelSemi.copyWith(
                      fontSize: 13,
                      color: const Color(0xFFA9763F),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static const _count = 12;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 110.h);
    final radius = size.height;
    final step = 2 * math.pi / _count;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.22);
    for (var i = 0; i < _count; i++) {
      final start = (i + animation.value) * step;
      canvas.drawPath(
        Path()
          ..moveTo(center.dx, center.dy)
          ..arcTo(
            Rect.fromCircle(center: center, radius: radius),
            start,
            step / 2,
            false,
          )
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter oldDelegate) => false;
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static const _colors = [Color(0xFFFFD86B), Colors.white, Color(0xFFF9A873)];
  // (가로 비율, 세로 비율, 크기)
  static const _stars = [
    (0.12, 0.34, 9.0),
    (0.86, 0.30, 11.0),
    (0.22, 0.52, 6.0),
    (0.78, 0.50, 7.0),
    (0.08, 0.66, 8.0),
    (0.92, 0.64, 9.0),
    (0.30, 0.40, 5.0),
    (0.70, 0.38, 5.0),
    (0.16, 0.80, 6.0),
    (0.85, 0.80, 6.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _stars.length; i++) {
      final (x, y, r) = _stars[i];
      final phase = math.sin(
        (animation.value + i / _stars.length) * 2 * math.pi,
      );
      final radius = r * (0.7 + 0.3 * phase);
      final center = Offset(size.width * x, size.height * y);
      final path = Path();
      for (var k = 0; k < 8; k++) {
        final angle = k * math.pi / 4;
        final length = k.isEven ? radius : radius * 0.35;
        final point =
            center + Offset(math.cos(angle), math.sin(angle)) * length;
        k == 0
            ? path.moveTo(point.dx, point.dy)
            : path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
        path..close(),
        Paint()
          ..color = _colors[i % _colors.length].withValues(
            alpha: 0.6 + 0.4 * phase.abs(),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) => false;
}
