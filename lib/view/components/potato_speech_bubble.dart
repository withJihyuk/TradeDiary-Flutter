import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:trade_diary/designSystem/color.dart';
import 'package:trade_diary/designSystem/fontsize.dart';
import 'package:trade_diary/util/emotion.dart';

const potatoInk = Color(0xFF5B4636);
const potatoGold = Color(0xFFFFD86B);
const potatoSoil = Color(0xFF826A56);

class PotatoSpeechBubble extends StatefulWidget {
  const PotatoSpeechBubble({
    super.key,
    this.text,
    this.action,
    this.onTap,
    this.sticker,
    this.child,
  });
  final String? text;
  final String? action;
  final VoidCallback? onTap;
  final String? sticker;
  final Widget? child;

  @override
  State<PotatoSpeechBubble> createState() => _PotatoSpeechBubbleState();
}

class _PotatoSpeechBubbleState extends State<PotatoSpeechBubble>
    with TickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final _typing = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _speak();
  }

  @override
  void didUpdateWidget(PotatoSpeechBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _speak();
  }

  void _speak() {
    _typing.duration = Duration(
      milliseconds: 45 * (widget.text?.characters.length ?? 0) + 1,
    );
    _pop.forward(from: 0);
    _typing.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    _typing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final face = Emotion.emotionMap[widget.sticker];
    final style = AppTextStyle.m3Semi.copyWith(color: potatoInk);
    return GestureDetector(
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: 0.8,
          end: 1,
        ).animate(CurvedAnimation(parent: _pop, curve: Curves.easeOutBack)),
        alignment: Alignment.bottomCenter,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              painter: _BubblePainter(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(20.w, 14.h, 20.w, 14.h + 10),
                child: AnimatedBuilder(
                  animation: _typing,
                  builder: (context, _) {
                    final text = widget.text?.characters;
                    final shown = text == null
                        ? 0
                        : (text.length * _typing.value).round();
                    final done = _typing.isCompleted;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (text != null)
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: text.take(shown).toString()),
                                TextSpan(
                                  text: text.skip(shown).toString(),
                                  style: const TextStyle(
                                    color: Colors.transparent,
                                  ),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                            style: style,
                            semanticsLabel: widget.text,
                          ),
                        ?widget.child,
                        if (widget.action != null) ...[
                          SizedBox(height: 8.h),
                          AnimatedOpacity(
                            opacity: done ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
                              decoration: BoxDecoration(
                                color: DiaryColor.globalMainColor,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.edit_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    widget.action!,
                                    style: AppTextStyle.labelSemi.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
            if (face != null)
              Positioned(
                top: -30,
                left: -28,
                child: Transform.rotate(
                  angle: -0.2,
                  child: Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x26000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Image.asset(face, excludeFromSemantics: true),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 10;
    final center = size.width / 2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, bottom),
          const Radius.circular(22),
        ),
      )
      ..moveTo(center - 10, bottom)
      ..lineTo(center, size.height)
      ..lineTo(center + 10, bottom)
      ..close();
    canvas.drawShadow(path, const Color(0x40000000), 4, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) => false;
}

class PotatoTap extends StatefulWidget {
  const PotatoTap({
    super.key,
    required this.child,
    this.onTap,
    this.nudge = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final bool nudge;

  @override
  State<PotatoTap> createState() => _PotatoTapState();
}

class _PotatoTapState extends State<PotatoTap>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1, end: 0.9), weight: 20),
    TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.08), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.08, end: 1), weight: 40),
  ]).animate(_controller);
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (widget.nudge) _controller.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        _controller.forward(from: 0);
        widget.onTap?.call();
      },
      child: ScaleTransition(
        scale: _scale,
        alignment: Alignment.bottomCenter,
        child: widget.child,
      ),
    );
  }
}
