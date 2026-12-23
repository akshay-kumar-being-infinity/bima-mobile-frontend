import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_config.dart';
import '../../../core/navigation/app_tab.dart';
import '../data/streak_models.dart';
import '../providers/streak_provider.dart';
import 'streak_celebration.dart';
import 'streak_visuals.dart';

class StreakIndicator extends ConsumerWidget {
  final bool isHome;

  const StreakIndicator({super.key, this.isHome = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(streakProvider);
    final summary = state.summary;
    final celebration = isHome ? state.homeCelebration : null;
    final beforeReveal =
        celebration != null &&
        !celebration.milestoneFollowup &&
        !state.revealingHome;
    final value = celebration?.summary ?? summary.valueOrNull;
    final count = beforeReveal
        ? celebration.previousStreak
        : value?.currentStreak;
    final completed = !beforeReveal && value?.completedToday == true;
    final unlocked = state.revealingHome
        ? celebration?.unlockedMilestone
        : null;
    final next = beforeReveal
        ? celebration.previousMilestone
        : unlocked ?? value?.nextMilestone;
    final hasError = summary.hasError && celebration == null;
    final accent = streakAccent(isDark);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Material(
      color: AppConfig.transparentColor,
      borderRadius: BorderRadius.circular(24),
      child: Ink(
        decoration: streakHeroDecoration(isDark),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push('/streak'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StreakFlame(size: 58, active: count != null && count > 0),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (count == null)
                            Text(
                              'Daily streak',
                              style: TextStyle(
                                color: AppConfig.bodyTextColor(isDark),
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            )
                          else
                            Semantics(
                              label: '$count day streak',
                              excludeSemantics: true,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(end: count.toDouble()),
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 650),
                                curve: Curves.easeOutCubic,
                                builder: (context, animated, _) => Text(
                                  '${animated.round()} day streak',
                                  style: TextStyle(
                                    color: AppConfig.bodyTextColor(isDark),
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            hasError
                                ? 'Could not refresh. Tap to retry.'
                                : value == null
                                ? 'Loading your streak…'
                                : completed
                                ? 'See you tomorrow!'
                                : count! > 0
                                ? 'Play an eligible quiz today.'
                                : 'Start your streak today.',
                            style: TextStyle(
                              color: AppConfig.mutedTextColor(isDark),
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: accent),
                  ],
                ),
                if (value != null && !hasError) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StreakStatusPill(
                        summary: value,
                        completedToday: completed,
                        currentStreak: count,
                      ),
                      if (next != null)
                        Text(
                          unlocked != null
                              ? '${unlocked.days}-day milestone unlocked!'
                              : next.remainingDays == 0
                              ? 'Next milestone: ${next.days} days'
                              : '${next.remainingDays} ${next.remainingDays == 1 ? 'day' : 'days'} to ${next.days}-day goal',
                          style: TextStyle(
                            color: AppConfig.bodyTextColor(isDark),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  if (next != null) ...[
                    const SizedBox(height: 9),
                    StreakProgressBar(
                      key: ValueKey(next.days),
                      milestone: next,
                      height: 5,
                    ),
                  ],
                  _StreakWeek(summary: value, completedToday: completed),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Monday-to-Sunday participation using the same monthly calendar data as
/// the details screen, including weeks spanning two months.
class _StreakWeek extends ConsumerWidget {
  final StreakSummary summary;
  final bool completedToday;
  const _StreakWeek({required this.summary, required this.completedToday});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = summary.today;
    final start = today.subtract(Duration(days: today.weekday - 1));
    final currentMonth = streakDayKey(today).substring(0, 7);
    final firstMonth = streakDayKey(start).substring(0, 7);
    final current = ref.watch(streakCalendarProvider(currentMonth)).valueOrNull;
    final first = firstMonth == currentMonth
        ? current
        : ref.watch(streakCalendarProvider(firstMonth)).valueOrNull;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);

    return StreakAnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: current == null || first == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 13),
              child: Row(
                children: List.generate(7, (index) {
                  final date = start.add(Duration(days: index));
                  return Expanded(
                    child: _WeekDay(
                      date: date,
                      today: today,
                      participated: date == today
                          ? completedToday
                          : first.days.contains(date) ||
                                current.days.contains(date),
                      accent: accent,
                      isDark: isDark,
                    ),
                  );
                }),
              ),
            ),
    );
  }
}

class _WeekDay extends StatelessWidget {
  final DateTime date;
  final DateTime today;
  final bool participated;
  final Color accent;
  final bool isDark;

  const _WeekDay({
    required this.date,
    required this.today,
    required this.participated,
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final isToday = date == today;
    final isFuture = date.isAfter(today);
    return Semantics(
      container: true,
      label:
          '${streakDayKey(date)}, ${participated
              ? 'participated'
              : isFuture
              ? 'upcoming'
              : 'no participation'}${isToday ? ', today' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][date.weekday - 1],
            style: TextStyle(
              color: isToday ? accent : AppConfig.mutedTextColor(isDark),
              fontSize: 11,
              fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) || !isToday
                ? Duration.zero
                : const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            width: 25,
            height: 25,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: participated
                  ? const LinearGradient(
                      colors: [AppConfig.coinGoldLight, AppConfig.accentOrange],
                    )
                  : null,
              color: participated ? null : AppConfig.subtleOverlay(isDark),
              border: isToday ? Border.all(color: accent, width: 1.5) : null,
            ),
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) || !isToday
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                ),
                child: child,
              ),
              child: participated
                  ? const Icon(
                      Icons.check_rounded,
                      key: ValueKey('tick'),
                      size: 16,
                      color: AppConfig.bodyTextLight,
                    )
                  : isToday
                  ? Icon(
                      Icons.local_fire_department_outlined,
                      key: const ValueKey('due'),
                      size: 16,
                      color: accent,
                    )
                  : isFuture
                  ? const SizedBox.shrink(key: ValueKey('future'))
                  : Icon(
                      Icons.remove_rounded,
                      key: const ValueKey('missed'),
                      size: 13,
                      color: AppConfig.mutedTextColor(isDark),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Public quizzes do not need a repeated eligibility label. Restricted
/// quizzes explicitly included by an admin get a compact, visible badge.
class StreakEligibilityBadge extends StatelessWidget {
  final String visibility;
  final bool streakEnabled;
  final EdgeInsetsGeometry padding;

  const StreakEligibilityBadge({
    super.key,
    required this.visibility,
    required this.streakEnabled,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    if (visibility != 'RESTRICTED' || !streakEnabled) {
      return const SizedBox.shrink();
    }
    final accent = streakAccent(
      Theme.of(context).brightness == Brightness.dark,
    );
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department_rounded, color: accent, size: 15),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Counts toward streak',
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps the pending event until it is actually presented, even if Home
/// is returning from a transition, the app resumes, or a modal push fails.
class StreakHomeCelebration extends ConsumerStatefulWidget {
  final Widget child;
  final Future<void> Function()? onDismissed;

  const StreakHomeCelebration({
    super.key,
    required this.child,
    this.onDismissed,
  });

  @override
  ConsumerState<StreakHomeCelebration> createState() =>
      _StreakHomeCelebrationState();
}

class _StreakHomeCelebrationState extends ConsumerState<StreakHomeCelebration>
    with WidgetsBindingObserver {
  bool _scheduled = false;
  bool _presenting = false;
  int _transitionRetries = 0;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleCelebration();
  }

  @override
  void dispose() {
    _retry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _isVisible =>
      mounted &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed) &&
      ref.read(selectedTabProvider) == AppTab.home &&
      ModalRoute.of(context)?.isCurrent == true;

  bool get _routeSettled {
    final route = ModalRoute.of(context);
    final primary = route?.animation;
    final secondary = route?.secondaryAnimation;
    return (primary == null || primary.isCompleted) &&
        (secondary == null || secondary.isDismissed);
  }

  void _retryPresentation() {
    _retry?.cancel();
    _retry = Timer(const Duration(milliseconds: 120), _scheduleCelebration);
  }

  void _scheduleCelebration() {
    if (!mounted || _scheduled || _presenting) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_isVisible) {
        _transitionRetries = 0;
        return;
      }
      // Give route transitions time to finish, but do not let a lingering
      // animation status permanently block a visible Home route.
      if (!_routeSettled && _transitionRetries++ < 1) {
        _retryPresentation();
        return;
      }
      _transitionRetries = 0;
      unawaited(_present());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _present() async {
    final controller = ref.read(streakProvider.notifier);
    var celebration = controller.beginHomeCelebration();
    final confirmationQuizId = ref.read(streakProvider).confirmationQuizId;
    if (celebration == null && confirmationQuizId == null) return;

    _presenting = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const reverseDuration = Duration(milliseconds: 220);
    var presented = false;
    var markScheduled = false;
    final confirmationTimeout =
        celebration == null && confirmationQuizId != null
        ? Timer(const Duration(seconds: 8), () {
            if (controller.mounted) {
              controller.dismissHomeConfirmation(confirmationQuizId);
            }
          })
        : null;

    void markVisible(BuildContext sheetContext, StreakCelebration confirmed) {
      if (markScheduled || presented) return;
      markScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        markScheduled = false;
        if (!sheetContext.mounted ||
            ModalRoute.of(sheetContext)?.isCurrent != true ||
            presented) {
          return;
        }
        presented = true;
        if (confirmed.unlockedMilestone != null) {
          HapticFeedback.heavyImpact();
        } else {
          HapticFeedback.mediumImpact();
        }
      });
    }

    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppConfig.transparentColor,
        sheetAnimationStyle: reduceMotion
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 260),
                reverseDuration: reverseDuration,
              ),
        builder: (sheetContext) => Consumer(
          builder: (context, modalRef, _) {
            final state = modalRef.watch(streakProvider);
            // The same sheet can start with a neutral confirmation screen
            // and reveal the actual credit once the worker commits it.
            if (celebration == null && state.homeCelebration != null) {
              celebration = controller.beginHomeCelebration();
            }
            final confirmed = celebration;
            if (confirmed != null) {
              markVisible(context, confirmed);
              return StreakAnimatedSize(
                duration: const Duration(milliseconds: 250),
                child: StreakCelebrationSheet(
                  key: ValueKey(confirmed.creditKey),
                  summary: confirmed.summary,
                  quizId: confirmed.quizId,
                ),
              );
            }

            final waiting =
                confirmationQuizId != null &&
                state.confirmationQuizId == confirmationQuizId;
            return StreakAnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: StreakConfirmationSheet(
                waiting: waiting,
                alreadyCompleted:
                    !waiting &&
                    state.summary.valueOrNull?.completedToday == true,
              ),
            );
          },
        ),
      );
    } catch (_) {
      confirmationTimeout?.cancel();
      final confirmed = celebration;
      if (confirmed != null) controller.releaseHomeCelebration(confirmed);
      _presenting = false;
      if (mounted) _retryPresentation();
      return;
    }

    confirmationTimeout?.cancel();
    if (confirmationQuizId != null && controller.mounted) {
      controller.dismissHomeConfirmation(confirmationQuizId);
    }

    final confirmed = celebration;
    if (confirmed == null || !presented) {
      if (confirmed != null) controller.releaseHomeCelebration(confirmed);
      _presenting = false;
      if (mounted) _retryPresentation();
      return;
    }

    if (!reduceMotion) await Future<void>.delayed(reverseDuration);
    try {
      if (_isVisible) await widget.onDismissed?.call();
    } catch (_) {
      // Home may have been removed during the scroll animation.
    } finally {
      if (controller.mounted) {
        controller.completeHomeCelebration(confirmed, animate: _isVisible);
      }
      _presenting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(streakProvider);
    final selected = ref.watch(selectedTabProvider);
    final isCurrent = ModalRoute.of(context)?.isCurrent == true;
    if ((state.homeCelebration != null || state.confirmationQuizId != null) &&
        !state.revealingHome &&
        selected == AppTab.home &&
        isCurrent) {
      _scheduleCelebration();
    }
    return widget.child;
  }
}
