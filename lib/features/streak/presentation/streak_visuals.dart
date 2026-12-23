import 'package:flutter/material.dart';

import '../../../config/app_config.dart';
import '../data/streak_models.dart';

Color streakAccent(bool isDark) =>
    AppConfig.accentOnSurface(isDark, AppConfig.accentOrange);

Color streakSuccess(bool isDark) =>
    AppConfig.accentOnSurface(isDark, AppConfig.successColor);

BoxDecoration streakHeroDecoration(bool isDark, {double radius = 24}) {
  final accent = streakAccent(isDark);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(
          AppConfig.accentOrange.withValues(alpha: isDark ? 0.13 : 0.10),
          AppConfig.cardColor(isDark),
        ),
        AppConfig.cardColor(isDark),
      ],
    ),
    border: Border.all(color: accent.withValues(alpha: isDark ? 0.24 : 0.18)),
    boxShadow: [
      BoxShadow(
        color: accent.withValues(alpha: isDark ? 0.05 : 0.07),
        blurRadius: 20,
        offset: const Offset(0, 6),
      ),
    ],
  );
}

/// A warm, layered flame emblem shared by the streak screens and celebration.
/// The flame remains recognizable in the empty and broken-streak states.
class StreakFlame extends StatelessWidget {
  final double size;
  final bool active;

  const StreakFlame({super.key, this.size = 56, this.active = true});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: active
                ? [
                    AppConfig.accentOrange.withValues(alpha: 0.25),
                    AppConfig.accentOrange.withValues(alpha: 0.05),
                  ]
                : [
                    AppConfig.strongOverlay(isDark),
                    AppConfig.subtleOverlay(isDark),
                  ],
          ),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.22)
                : AppConfig.borderColor(isDark),
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppConfig.accentOrange.withValues(alpha: 0.16),
                    blurRadius: size * 0.22,
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.all(size * 0.12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: active
                  ? AppConfig.accentOrange.withValues(alpha: 0.20)
                  : AppConfig.borderColor(isDark),
            ),
          ),
          child: Center(
            child: active
                ? ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppConfig.coinGoldLight,
                        AppConfig.accentOrange,
                        AppConfig.accentCoral,
                      ],
                    ).createShader(bounds),
                    child: Icon(
                      Icons.local_fire_department_rounded,
                      size: size * 0.59,
                      color: AppConfig.whiteColor,
                    ),
                  )
                : Icon(
                    Icons.local_fire_department_outlined,
                    size: size * 0.52,
                    color: AppConfig.mutedTextColor(isDark),
                  ),
          ),
        ),
      ),
    );
  }
}

class StreakStatusPill extends StatelessWidget {
  final StreakSummary summary;
  final bool? completedToday;
  final int? currentStreak;

  const StreakStatusPill({
    super.key,
    required this.summary,
    this.completedToday,
    this.currentStreak,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final completed = completedToday ?? summary.completedToday;
    final color = completed ? streakSuccess(isDark) : streakAccent(isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            completed ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              completed
                  ? 'Saved today'
                  : (currentStreak ?? summary.currentStreak) > 0
                  ? 'Due today'
                  : 'Start today',
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bypass the size-animation render object entirely when Reduce Motion is
/// enabled, so asynchronously loaded content can resize immediately.
class StreakAnimatedSize extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const StreakAnimatedSize({
    super.key,
    required this.child,
    required this.duration,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSize(
      duration: duration,
      alignment: Alignment.topCenter,
      child: child,
    );
  }
}

/// Animate actual backend milestone progress and respect reduced motion.
class StreakProgressBar extends StatelessWidget {
  final NextMilestone milestone;
  final double height;

  const StreakProgressBar({
    super.key,
    required this.milestone,
    this.height = 7,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = milestone.days > 0
        ? (milestone.progressDays / milestone.days).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return Semantics(
      label: '${milestone.progressDays} of ${milestone.days} streak days',
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: progress),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => LayoutBuilder(
            builder: (context, constraints) => Container(
              height: height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppConfig.accentOrange.withValues(
                  alpha: isDark ? 0.16 : 0.12,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerLeft,
              child: Container(
                width: constraints.maxWidth * value,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(
                    colors: [AppConfig.coinGold, AppConfig.accentOrange],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
