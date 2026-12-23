import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../../coins/presentation/coin_amount_chip.dart';
import '../../coins/presentation/coin_basics.dart';
import '../data/streak_models.dart';
import 'streak_visuals.dart';

/// A single, dismissible celebration, shown once after the server confirms
/// this quiz earned today's daily credit.
class StreakCelebrationSheet extends StatelessWidget {
  final StreakSummary summary;
  final String quizId;

  const StreakCelebrationSheet({
    super.key,
    required this.summary,
    required this.quizId,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    final rewards = summary.milestonesEarnedIn(quizId);
    if (rewards.isNotEmpty) {
      return MilestoneCelebrationSheet(summary: summary, rewards: rewards);
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(
                  AppConfig.accentOrange.withValues(
                    alpha: isDark ? 0.14 : 0.12,
                  ),
                  AppConfig.cardColor(isDark),
                ),
                AppConfig.cardColor(isDark),
              ],
              stops: const [0, 0.7],
            ),
            border: Border.all(color: accent.withValues(alpha: 0.19)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppConfig.strongBorderColor(isDark),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) => CustomPaint(
                      painter: _SparkBurst(progress: value),
                      child: SizedBox(
                        width: 180,
                        height: 138,
                        child: Center(
                          child: Transform.scale(
                            scale:
                                0.72 +
                                0.28 * Curves.easeOutBack.transform(value),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                    child: const StreakFlame(size: 108),
                  ),
                  Semantics(
                    label: '${summary.currentStreak} day streak',
                    excludeSemantics: true,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: math
                            .max(0, summary.currentStreak - 1)
                            .toDouble(),
                        end: summary.currentStreak.toDouble(),
                      ),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 750),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => Text(
                        '${value.round()}',
                        style: TextStyle(
                          fontSize: 54,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -2,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'day streak',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppConfig.bodyTextColor(isDark),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Streak secured!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      color: AppConfig.bodyTextColor(isDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    summary.currentStreak == 1
                        ? 'Your streak starts today. See you tomorrow!'
                        : 'Keep the flame alive. Come back tomorrow!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppConfig.mutedTextColor(isDark),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConfig.primaryColor,
                        foregroundColor: AppConfig.bodyTextLight,
                        minimumSize: const Size.fromHeight(52),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'OK',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A different, gold achievement experience for a real milestone reward.
class MilestoneCelebrationSheet extends StatelessWidget {
  final StreakSummary summary;
  final List<AchievedMilestone> rewards;

  const MilestoneCelebrationSheet({
    super.key,
    required this.summary,
    required this.rewards,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppConfig.coinTextColor(isDark);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final total = rewards.fold<int>(
      0,
      (sum, reward) => sum + reward.coinsAwarded,
    );
    return _RewardSheetFrame(
      accent: AppConfig.coinGold,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetHandle(),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 1500),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => CustomPaint(
              painter: _MilestoneBurst(progress: value),
              child: SizedBox(
                width: 230,
                height: 142,
                child: Center(
                  child: Transform.rotate(
                    angle: -0.18 * (1 - value),
                    child: Transform.scale(
                      scale: 0.5 + 0.5 * Curves.easeOutBack.transform(value),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
            child: const _TrophyMedallion(),
          ),
          Text(
            rewards.length == 1
                ? 'Milestone unlocked!'
                : 'Milestones unlocked!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: gold,
              fontSize: 27,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.7,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            rewards.length == 1
                ? '${rewards.single.days}-day milestone'
                : '${rewards.length} streak milestones',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppConfig.bodyTextColor(isDark),
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: streakSuccess(isDark).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: streakSuccess(isDark),
                ),
                Text(
                  'Streak secured!',
                  style: TextStyle(
                    color: streakSuccess(isDark),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${summary.currentStreak} days',
                  style: TextStyle(
                    color: AppConfig.bodyTextColor(isDark),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppConfig.coinSurfaceColor(isDark),
                  AppConfig.coinGold.withValues(alpha: isDark ? 0.08 : 0.14),
                ],
              ),
              border: Border.all(color: AppConfig.coinBorderColor(isDark)),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppConfig.coinGold.withValues(alpha: 0.12),
                  blurRadius: 16,
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  'BI COINS REWARDED',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: gold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 1050),
                      curve: Curves.easeOutBack,
                      builder: (_, value, child) => Transform.scale(
                        scale: 0.6 + 0.4 * value,
                        child: child,
                      ),
                      child: const CoinIcon(size: 42),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Semantics(
                          label: '${formatCoins(total)} BI Coins added',
                          excludeSemantics: true,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: total.toDouble()),
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 1150),
                            curve: Curves.easeOutCubic,
                            builder: (_, value, _) => Text(
                              '+${formatCoins(value.round())}',
                              style: TextStyle(
                                fontSize: 44,
                                height: 1.05,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1,
                                color: gold,
                                fontFeatures: const [
                                  ui.FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'Added to your balance',
                  style: TextStyle(
                    color: AppConfig.mutedTextColor(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (rewards.length > 1)
                  for (final reward in rewards)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${reward.days}-day milestone',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          CoinAmountChip(amount: reward.coinsAwarded),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const _SheetButton(label: 'OK'),
        ],
      ),
    );
  }
}

class _TrophyMedallion extends StatelessWidget {
  const _TrophyMedallion();

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 112,
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppConfig.coinGoldLight,
          AppConfig.coinGold,
          AppConfig.coinGoldDeep,
        ],
      ),
      border: Border.all(color: AppConfig.coinGoldLight, width: 2),
      boxShadow: [
        BoxShadow(
          color: AppConfig.coinGold.withValues(alpha: 0.40),
          blurRadius: 32,
        ),
      ],
    ),
    child: Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppConfig.coinInk.withValues(alpha: 0.24),
          width: 2,
        ),
        gradient: const RadialGradient(
          colors: [AppConfig.coinGoldLight, AppConfig.coinGold],
        ),
      ),
      child: const Icon(
        Icons.emoji_events_rounded,
        size: 61,
        color: AppConfig.coinInk,
      ),
    ),
  );
}

class _MilestoneBurst extends CustomPainter {
  final double progress;
  const _MilestoneBurst({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final angle = 2 * math.pi * i / 12;
      final direction = Offset(math.cos(angle), math.sin(angle));
      paint.color = AppConfig.coinGold.withValues(alpha: 0.20);
      paint.strokeWidth = 2;
      canvas.drawLine(center + direction * 62, center + direction * 80, paint);
    }
    if (progress >= 1) return;
    for (var i = 0; i < 20; i++) {
      final angle = 2 * math.pi * i / 20;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final spread = 45 + (i.isEven ? 54 : 35) * progress;
      final point = center + direction * spread;
      paint.color = [
        AppConfig.coinGoldLight,
        AppConfig.accentOrange,
        AppConfig.primaryColor,
      ][i % 3].withValues(alpha: (1 - progress).clamp(0.0, 1.0).toDouble());
      if (i.isEven) {
        final radius = 2.5 + (1 - progress) * 3;
        canvas.drawCircle(point, radius, paint);
      } else {
        final cross = Offset(-direction.dy, direction.dx);
        paint.strokeWidth = 2.5;
        canvas.drawLine(point - direction * 4, point + direction * 4, paint);
        canvas.drawLine(point - cross * 3, point + cross * 3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MilestoneBurst oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Immediate, honest feedback when the quiz ended but its asynchronous
/// streak job is still processing. This sheet transitions to the confirmed
/// daily or milestone reward without a second popup.
class StreakConfirmationSheet extends StatelessWidget {
  final bool waiting;
  final bool alreadyCompleted;

  const StreakConfirmationSheet({
    super.key,
    required this.waiting,
    this.alreadyCompleted = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    return _RewardSheetFrame(
      accent: AppConfig.accentOrange,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetHandle(),
          const SizedBox(height: 22),
          const StreakFlame(size: 80),
          const SizedBox(height: 16),
          Text(
            waiting
                ? 'Securing your streak…'
                : alreadyCompleted
                ? 'Today’s streak is saved'
                : 'Streak update pending',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: AppConfig.bodyTextColor(isDark),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            waiting
                ? 'Confirming your quiz participation.'
                : alreadyCompleted
                ? 'Come back tomorrow to keep it going.'
                : 'Your streak will update when processing finishes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppConfig.mutedTextColor(isDark),
              fontSize: 14,
            ),
          ),
          if (waiting) ...[
            const SizedBox(height: 18),
            if (MediaQuery.disableAnimationsOf(context))
              Icon(Icons.hourglass_bottom_rounded, color: accent)
            else
              CircularProgressIndicator(strokeWidth: 3, color: accent),
          ],
          const SizedBox(height: 18),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _RewardSheetFrame extends StatelessWidget {
  final Widget child;
  final Color accent;
  const _RewardSheetFrame({required this.child, required this.accent});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(
                  accent.withValues(alpha: isDark ? 0.18 : 0.16),
                  AppConfig.cardColor(isDark),
                ),
                AppConfig.cardColor(isDark),
              ],
              stops: const [0, 0.9],
            ),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();
  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 4,
    decoration: BoxDecoration(
      color: AppConfig.strongBorderColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      borderRadius: BorderRadius.circular(999),
    ),
  );
}

class _SheetButton extends StatelessWidget {
  final String label;
  const _SheetButton({required this.label});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: ElevatedButton(
      onPressed: () => Navigator.of(context).pop(),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppConfig.primaryColor,
        foregroundColor: AppConfig.bodyTextLight,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    ),
  );
}

/// A short, finite warm spark burst. There is no repeating animation or
/// rendering work once the celebration entrance finishes.
class _SparkBurst extends CustomPainter {
  final double progress;

  const _SparkBurst({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress >= 1) return;
    final origin = size.center(Offset.zero);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var index = 0; index < 12; index++) {
      final angle = index * 2 * math.pi / 12;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final distance = 47 + progress * (index.isEven ? 34 : 20);
      final point = origin + direction * distance;
      paint.color = (index.isEven ? AppConfig.coinGold : AppConfig.accentOrange)
          .withValues(alpha: (1 - progress) * 0.95);
      paint.strokeWidth = 2.5;
      if (index.isEven) {
        canvas.drawLine(point - direction * 3, point + direction * 5, paint);
      } else {
        canvas.drawCircle(point, 2.5 * (1 - progress), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SparkBurst oldDelegate) =>
      progress != oldDelegate.progress;
}
