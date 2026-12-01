import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:trade_diary/designSystem/color.dart';
import 'package:trade_diary/designSystem/fontsize.dart';
import 'package:trade_diary/provider/profile_provider.dart';
import 'package:trade_diary/router.dart';
import 'package:trade_diary/view/components/potato_speech_bubble.dart';
import 'package:trade_diary/viewModel/profile_model.dart';

enum _Step { asleep, hello, name, story }

class StartPage extends ConsumerStatefulWidget {
  const StartPage({super.key});
  @override
  ConsumerState<StartPage> createState() => _StartPageState();
}

class _StartPageState extends ConsumerState<StartPage>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  _Step _step = _Step.asleep;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pulse.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    if (_saving) return;
    final value = _controller.text.trim();
    if (value.isEmpty || value.length > 30) {
      setState(() => _error = '이름은 1자 이상 30자 이내로 지어 주세요');
      return;
    }
    setState(() => _saving = true);
    try {
      await ProfileViewModel().setNickname(value);
      ref.invalidate(profileProvider);
      if (!mounted) return;
      _focusNode.unfocus();
      setState(() => _step = _Step.story);
    } catch (e, st) {
      unawaited(Sentry.captureException(e, stackTrace: st));
      if (mounted) setState(() => _error = '이름을 저장하지 못했어요. 다시 시도해 주세요');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _writeFirstDiary() {
    PageRouter.router.go('/home');
    PageRouter.router.push('/write');
  }

  void _next() {
    switch (_step) {
      case _Step.asleep:
        _pulse.stop();
        setState(() => _step = _Step.hello);
      case _Step.hello:
        setState(() => _step = _Step.name);
        _focusNode.requestFocus();
      case _Step.name:
        _focusNode.requestFocus();
      case _Step.story:
        _writeFirstDiary();
    }
  }

  Widget? _buildBubble() {
    switch (_step) {
      case _Step.asleep:
        return _buildWakeHint();
      case _Step.hello:
        return PotatoSpeechBubble(
          text: '앗, 깜짝이야! 안녕?\n나는 방금 심어진 감자야',
          onTap: _next,
        );
      case _Step.name:
        return PotatoSpeechBubble(
          text: '내 이름을 지어줄래?',
          child: _buildNameField(),
        );
      case _Step.story:
        return PotatoSpeechBubble(
          text: '${_controller.text.trim()}! 마음에 들어\n네 이야기를 들으면 나는 쑥쑥 자라',
          action: '첫 이야기 들려주기',
          onTap: _writeFirstDiary,
        );
    }
  }

  Widget _buildWakeHint() {
    return GestureDetector(
      onTap: _next,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, -5 * math.sin(_pulse.value * 4 * math.pi).abs()),
          child: child,
        ),
        child: Container(
          margin: EdgeInsets.only(bottom: 14.h),
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(100),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.touch_app_rounded,
                size: 18,
                color: DiaryColor.globalMainColor,
              ),
              const SizedBox(width: 6),
              Text(
                '톡톡, 새싹 깨우기',
                style: AppTextStyle.labelSemi.copyWith(color: potatoInk),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSleepMarks() {
    return [
      Positioned(
        bottom: 82.h,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) {
            final t = _pulse.value;
            return Container(
              width: 44 + 60 * t,
              height: 44 + 60 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.9 * (1 - t)),
                  width: 3,
                ),
              ),
            );
          },
        ),
      ),
      Positioned(
        bottom: 112.h,
        child: Transform.translate(
          offset: Offset(52.w, 0),
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 3; i++)
                  Opacity(
                    opacity: (_pulse.value * 4 - i).clamp(0.0, 1.0),
                    child: Text(
                      i == 2 ? 'Z' : 'z',
                      style: AppTextStyle.m3Semi.copyWith(
                        fontSize: (13 + 4 * i).sp,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildNameField() {
    return Padding(
      padding: EdgeInsets.only(top: 6.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 150.w,
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: !_saving,
                  maxLength: 30,
                  textAlign: TextAlign.center,
                  textInputAction: TextInputAction.done,
                  cursorColor: DiaryColor.globalMainColor,
                  style: AppTextStyle.m1Semi.copyWith(color: potatoInk),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: '감자 이름',
                    hintStyle: AppTextStyle.m1Semi.copyWith(
                      color: DiaryMainGrey.grey400,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(
                        color: DiaryColor.globalMainColor,
                        width: 2,
                      ),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(
                        color: DiaryColor.globalMainColor,
                        width: 2,
                      ),
                    ),
                    disabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(
                        color: DiaryMainGrey.grey300,
                        width: 2,
                      ),
                    ),
                  ),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _saveName(),
                ),
              ),
              SizedBox(width: 8.w),
              IconButton.filled(
                tooltip: '이 이름으로 하기',
                onPressed: _saving || _controller.text.trim().isEmpty
                    ? null
                    : _saveName,
                style: IconButton.styleFrom(
                  backgroundColor: DiaryColor.globalMainColor,
                  disabledBackgroundColor: DiaryMainGrey.grey100,
                ),
                icon: const Icon(Icons.check_rounded, color: Colors.white),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: EdgeInsets.only(top: 6.h),
              child: Text(
                _error!,
                style: AppTextStyle.labelRegular.copyWith(
                  fontSize: 12,
                  color: DiaryColor.errorColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bubble = _buildBubble();
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: potatoSoil,
      body: Column(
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
              child: SafeArea(
                bottom: false,
                child: Stack(
                  children: [
                    Positioned(
                      top: 38.h,
                      right: 13.w,
                      child: Image.asset(
                        'assets/images/character/sun.png',
                        width: 132.w,
                      ),
                    ),
                    Positioned(
                      top: 56.h,
                      left: 32.w,
                      child: Image.asset(
                        'assets/images/character/cloud.png',
                        width: 102.w,
                      ),
                    ),
                    Positioned.fill(
                      child: SingleChildScrollView(
                        reverse: true,
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 32.w),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                      scale: animation,
                                      alignment: Alignment.bottomCenter,
                                      child: child,
                                    ),
                                child: KeyedSubtree(
                                  key: ValueKey(_step),
                                  child: bubble ?? const SizedBox(),
                                ),
                              ),
                            ),
                            Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                const SizedBox(width: double.infinity),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  height: 52.h,
                                  child: const ColoredBox(color: potatoSoil),
                                ),
                                if (_step == _Step.asleep)
                                  ..._buildSleepMarks(),
                                PotatoTap(
                                  nudge: _step == _Step.asleep,
                                  onTap: _next,
                                  child: Image.asset(
                                    'assets/images/character/img-potato-1lv.png',
                                    height: 132.h,
                                    excludeFromSemantics: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: typing ? 16.h : 170.h,
              alignment: Alignment.topCenter,
              padding: EdgeInsets.only(top: 24.h),
              child: typing
                  ? null
                  : switch (_step) {
                      _Step.story => TextButton(
                        onPressed: () => PageRouter.router.go('/home'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          textStyle: AppTextStyle.labelSemi,
                        ),
                        child: const Text('나중에 들려줄게요'),
                      ),
                      _ => null,
                    },
            ),
          ),
        ],
      ),
    );
  }
}
