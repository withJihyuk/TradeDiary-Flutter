import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trade_diary/designSystem/color.dart';
import 'package:trade_diary/designSystem/fontsize.dart';
import 'package:trade_diary/model/profile.dart';
import 'package:trade_diary/provider/diary_list.dart';
import 'package:trade_diary/provider/profile_provider.dart';
import 'package:trade_diary/provider/widget_update_provider.dart';
import 'package:trade_diary/router.dart';
import 'package:trade_diary/util/diary_post_date_util.dart';
import 'package:trade_diary/util/level.dart';
import 'package:trade_diary/view/components/potato_growth.dart';
import 'package:trade_diary/view/components/potato_speech_bubble.dart';
import 'package:trade_diary/viewModel/profile_model.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  @override
  void initState() {
    super.initState();
    _checkFirstLogin();
  }

  Future<void> _checkFirstLogin() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('has_seen_welcome') == true) return;
    final ProfileModel profile;
    try {
      profile =
          ref.read(profileProvider).value ?? await ProfileViewModel().getInfo();
    } catch (_) {
      return;
    }
    await prefs.setBool('has_seen_welcome', true);
    if (profile.exp == 0 && mounted) PageRouter.router.go('/start');
  }

  void _write() => PageRouter.router.push('/write');

  Widget? _buildMood() {
    final exp = ref.watch(profileProvider).value?.exp;
    final remaining = exp == null ? null : LevelSystem().getRemainingExp(exp);
    final soon = remaining == 1;
    final today = ref.watch(todayDiaryProvider);
    if (today != null) {
      return PotatoSpeechBubble(
        text: soon
            ? '내일 한 편만 더 들으면\n나 달라질 것 같아!'
            : remaining == 0
            ? '네 덕분에 이만큼 자랐어!\n내일도 들려줄 거지?'
            : '오늘 이야기 잘 들었어!\n내일도 들려줄 거지?',
        sticker: today.emotion,
      );
    }
    final diaries = ref.watch(diaryListProvider).value;
    if (diaries == null) return null;
    if (diaries.isEmpty) {
      return PotatoSpeechBubble(
        text: '안녕! 네 첫 이야기를\n기다리고 있어',
        action: '첫 이야기 들려주기',
        onTap: _write,
      );
    }
    final last = diaries
        .map(diaryDateOnly)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final away = ref.watch(koreanDayProvider).difference(last).inDays >= 3;
    return PotatoSpeechBubble(
      text: away
          ? '보고 싶었어…\n그동안 어떻게 지냈어?'
          : soon
          ? '한 편만 더 들으면\n나 달라질 것 같아!'
          : '오늘은 어떤 하루였어?',
      action: away ? '오랜만에 들려주기' : '오늘 이야기 들려주기',
      onTap: _write,
    );
  }

  Widget _buildHeader() {
    final mood = _buildMood();
    return Stack(
      children: [
        _buildHeaderImages(),
        if (mood != null)
          Positioned(
            left: 24.w,
            right: 24.w,
            bottom: 0,
            child: Center(child: mood),
          ),
      ],
    );
  }

  Widget _buildHeaderImages() {
    final exp = ref.watch(profileProvider).value?.exp;
    return SizedBox(
      height: 282.h,
      child: Stack(
        children: [
          Positioned(
            top: 38.h,
            left: 245.w,
            child: Image.asset(
              "assets/images/character/sun.png",
              width: 132.w,
              height: 135.h,
            ),
          ),
          Positioned(top: 44.h, left: 24.w, child: _buildDream(exp)),
        ],
      ),
    );
  }

  // 구름 속 다음 모습은 실루엣에서 시작해 진행될수록 또렷해진다.
  Widget _buildDream(int? exp) {
    final levels = LevelSystem();
    final target = exp == null ? 0 : levels.expToNextLevel(exp);
    final progress = target == 0 ? 0.0 : levels.getEarnedExp(exp!) / target;
    final asset = exp == null || target == 0
        ? null
        : 'assets/images/character/img-potato-${levels.getLevel(exp) + 1}lv.png';
    return SizedBox(
      width: 136.w,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset("assets/images/character/cloud.png", width: 136.w),
          if (asset != null)
            Padding(
              padding: EdgeInsets.only(top: 14.h),
              child: SizedBox(
                width: 62.w,
                height: 40.h,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.asset(
                      asset,
                      color: Colors.white.withValues(alpha: 0.85),
                      excludeFromSemantics: true,
                    ),
                    Opacity(
                      opacity: (progress * 0.85).clamp(0.0, 1.0),
                      child: Image.asset(asset, excludeFromSemantics: true),
                    ),
                    if (progress == 0)
                      Text(
                        '?',
                        style: AppTextStyle.m2Semi.copyWith(
                          color: const Color(0xFF6FA5C4),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLevelInfo(
    String nickname,
    int level,
    int earned,
    int target,
    int remaining,
  ) {
    final max = target == 0;
    final accent = max || remaining == 1;
    return Padding(
      padding: EdgeInsets.fromLTRB(32.w, max ? 212.h : 254.h, 32.w, 8.h),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  "LV.$level  $nickname",
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.m2Semi.copyWith(color: Colors.white),
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent ? potatoGold : const Color(0xFF6B5645),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text.rich(
                  TextSpan(
                    children: max
                        ? const [TextSpan(text: 'MAX')]
                        : remaining == 1
                        ? const [TextSpan(text: '딱 한 편 남았어요')]
                        : [
                            TextSpan(
                              text: '다음 모습까지 ',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.75),
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            TextSpan(text: '$remaining편'),
                          ],
                  ),
                  style: AppTextStyle.labelSemi.copyWith(
                    fontSize: 12.sp,
                    height: 1.3,
                    color: accent ? potatoInk : potatoGold,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 4.h),
          GrowthBar(
            progress: max ? 1 : earned / target,
            nextLevel: max ? null : level + 1,
          ),
          if (max) ...[SizedBox(height: 8.h), _buildFullyGrown()],
        ],
      ),
    );
  }

  Widget _buildFullyGrown() {
    final diaries = ref.watch(diaryListProvider).value ?? const [];
    final days = diaries.isEmpty
        ? 0
        : ref
                  .watch(koreanDayProvider)
                  .difference(
                    diaries
                        .map(diaryDateOnly)
                        .reduce((a, b) => a.isBefore(b) ? a : b),
                  )
                  .inDays +
              1;
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(value, style: AppTextStyle.h4Semi.copyWith(color: Colors.white)),
          Text(
            label,
            style: AppTextStyle.labelRegular.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        border: Border.all(
          color: potatoGold.withValues(alpha: 0.7),
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.emoji_events_rounded,
                color: potatoGold,
                size: 20,
              ),
              SizedBox(width: 6.w),
              Text(
                '끝까지 키워냈어요!',
                style: AppTextStyle.m3Semi.copyWith(color: potatoGold),
              ),
            ],
          ),
          SizedBox(height: 4.h),
          Row(
            children: [
              stat('${diaries.length}편', '들려준 이야기'),
              stat('$days일', '함께한 시간'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCharacterSection(ProfileModel profile) {
    final levels = LevelSystem();
    final level = levels.getLevel(profile.exp);
    final target = levels.expToNextLevel(profile.exp);
    final earned = levels.getEarnedExp(profile.exp);

    return Stack(
      children: [
        Positioned(
          top: 98.h,
          left: 0,
          right: 0,
          bottom: 0,
          child: const ColoredBox(color: potatoSoil),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: PotatoTap(
            onTap: ref.watch(todayDiaryProvider) == null ? _write : null,
            child: Image.asset(
              'assets/images/character/img-potato-${level}lv.png',
              height: 164.h,
            ),
          ),
        ),
        _buildLevelInfo(
          profile.nickname,
          level,
          earned,
          target,
          levels.getRemainingExp(profile.exp),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileProvider);
    ref.watch(widgetUpdateProvider);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              DiaryColor.backgroundColor,
              DiaryColor.backgroundColor.withValues(alpha: 0.5),
            ],
          ),
        ),
        width: double.infinity,
        height: double.infinity,
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: profileState.when(
                  data: _buildCharacterSection,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) =>
                      const Center(child: Text('오류가 발생했거나 연결에 문제가 있어요.')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
