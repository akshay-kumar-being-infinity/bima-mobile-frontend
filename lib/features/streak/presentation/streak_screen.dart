import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_config.dart';
import '../../coins/presentation/coin_amount_chip.dart';
import '../../coins/presentation/coin_basics.dart';
import '../data/streak_models.dart';
import '../providers/streak_provider.dart';
import 'streak_visuals.dart';

class StreakScreen extends ConsumerStatefulWidget {
  const StreakScreen({super.key});

  @override
  ConsumerState<StreakScreen> createState() => _StreakScreenState();
}

class _StreakScreenState extends ConsumerState<StreakScreen> {
  DateTime? _selectedMonth;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(streakProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final response = ref.watch(streakProvider.select((state) => state.summary));
    final summary = response.valueOrNull;
    return Scaffold(
      backgroundColor: AppConfig.scaffoldColor(isDark),
      appBar: AppBar(
        title: const Text(
          'Your streak',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
      ),
      body: summary == null
          ? Center(
              child: response.hasError
                  ? _Retry(
                      message: 'Could not load your streak.',
                      onRetry: () =>
                          ref.read(streakProvider.notifier).refresh(),
                    )
                  : CircularProgressIndicator(color: streakAccent(isDark)),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: RefreshIndicator(
                  color: streakAccent(isDark),
                  onRefresh: () async {
                    await ref.read(streakProvider.notifier).refresh();
                    if (mounted) ref.invalidate(streakCalendarProvider);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (response.hasError)
                        _Retry(
                          message: 'Could not refresh your streak.',
                          onRetry: () =>
                              ref.read(streakProvider.notifier).refresh(),
                        ),
                      _SummaryCard(summary: summary),
                      const SizedBox(height: 18),
                      _CalendarCard(
                        month:
                            _selectedMonth ??
                            DateTime.utc(
                              summary.today.year,
                              summary.today.month,
                            ),
                        today: summary.today,
                        onMonthChanged: (month) =>
                            setState(() => _selectedMonth = month),
                      ),
                      const SizedBox(height: 18),
                      _MilestonesCard(summary: summary),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppConfig.cardColor(isDark),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppConfig.borderColor(isDark)),
        boxShadow: [
          BoxShadow(
            color: AppConfig.shadowColor(isDark, lightOpacity: 0.035),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final StreakSummary summary;
  const _SummaryCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    final recordColor = AppConfig.coinTextColor(isDark);
    final lastDate = summary.lastParticipationDate;

    return Container(
      key: const ValueKey('streak-summary-card'),
      padding: const EdgeInsets.all(16),
      decoration: streakHeroDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StreakStat(
                  label: 'Current streak',
                  value: summary.currentStreak,
                  color: accent,
                  icon: StreakFlame(
                    size: 44,
                    active: summary.currentStreak > 0,
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 60,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: AppConfig.strongBorderColor(isDark),
              ),
              Expanded(
                child: _StreakStat(
                  label: 'Longest streak',
                  value: summary.longestStreak,
                  color: recordColor,
                  icon: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppConfig.coinSurfaceColor(isDark),
                      border: Border.all(
                        color: AppConfig.coinBorderColor(isDark),
                      ),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: recordColor,
                      size: 25,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: AppConfig.borderColor(isDark)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StreakStatusPill(summary: summary),
              if (lastDate != null)
                Text(
                  'Last played ${lastDate.day} ${_months[lastDate.month - 1].substring(0, 3)}${lastDate.year == summary.today.year ? '' : ' ${lastDate.year}'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppConfig.mutedTextColor(isDark),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            summary.completedToday
                ? 'Come back tomorrow to keep your streak alive.'
                : 'Answer one question in an eligible quiz today (IST).',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: AppConfig.bodyTextColor(isDark),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final Widget icon;

  const _StreakStat({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$value',
                  style: TextStyle(
                    fontSize: 34,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _dateLabel(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';

class _CalendarCard extends ConsumerWidget {
  final DateTime month;
  final DateTime today;
  final ValueChanged<DateTime> onMonthChanged;
  const _CalendarCard({
    required this.month,
    required this.today,
    required this.onMonthChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    final key = streakDayKey(month).substring(0, 7);
    final calendar = ref.watch(streakCalendarProvider(key));

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Participation calendar',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: month.year == 1 && month.month == 1
                    ? null
                    : () => onMonthChanged(
                        DateTime.utc(month.year, month.month - 1),
                      ),
                icon: const Icon(Icons.chevron_left_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: AppConfig.subtleOverlay(isDark),
                ),
              ),
              Expanded(
                child: Text(
                  '${_months[month.month - 1]} ${month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: month.isBefore(DateTime.utc(today.year, today.month))
                    ? () => onMonthChanged(
                        DateTime.utc(month.year, month.month + 1),
                      )
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: AppConfig.subtleOverlay(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          StreakAnimatedSize(
            duration: const Duration(milliseconds: 220),
            child: calendar.when(
              loading: () => SizedBox(
                height: 168,
                child: Center(child: CircularProgressIndicator(color: accent)),
              ),
              error: (_, _) => _Retry(
                message: 'Could not load this month.',
                onRetry: () => ref.invalidate(streakCalendarProvider(key)),
              ),
              data: (data) => _CalendarGrid(month: month, data: data),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarGrid extends StatelessWidget {
  final DateTime month;
  final StreakCalendar data;

  const _CalendarGrid({required this.month, required this.data});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = streakAccent(isDark);
    final offset = month.weekday - 1;
    final dayCount = DateTime.utc(month.year, month.month + 1, 0).day;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final day in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: TextStyle(
                      color: AppConfig.mutedTextColor(isDark),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: offset + dayCount,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            crossAxisSpacing: 4,
            mainAxisSpacing: 5,
          ),
          itemBuilder: (context, index) {
            if (index < offset) return const SizedBox.shrink();
            final date = DateTime.utc(
              month.year,
              month.month,
              index - offset + 1,
            );
            final completed = data.days.contains(date);
            final isToday = date == data.today;
            final isFuture = date.isAfter(data.today);
            return Semantics(
              label:
                  '${_dateLabel(date)}, ${completed
                      ? 'participated'
                      : isFuture
                      ? 'upcoming'
                      : 'no participation'}${isToday ? ', today' : ''}',
              excludeSemantics: true,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: completed
                      ? const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppConfig.coinGoldLight,
                            AppConfig.accentOrange,
                          ],
                        )
                      : null,
                  color: !completed
                      ? (isToday
                            ? accent.withValues(alpha: 0.12)
                            : AppConfig.subtleOverlay(isDark))
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  border: isToday ? Border.all(color: accent, width: 2) : null,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: completed || isToday
                        ? FontWeight.w900
                        : FontWeight.w500,
                    color: completed
                        ? AppConfig.bodyTextLight
                        : isToday
                        ? accent
                        : isFuture
                        ? AppConfig.mutedTextColor(isDark)
                              .withValues(alpha: 0.60)
                        : AppConfig.bodyTextColor(isDark),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppConfig.coinGoldLight, AppConfig.accentOrange],
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 5),
                const Text('Participated', style: TextStyle(fontSize: 11)),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    border: Border.all(color: accent, width: 2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 5),
                const Text('Today', style: TextStyle(fontSize: 11)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          '${data.days.length} days this month',
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

class _MilestonesCard extends StatelessWidget {
  final StreakSummary summary;
  const _MilestonesCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final next = summary.nextMilestone;
    final accent = streakAccent(isDark);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Milestones',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 14),
          if (next != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppConfig.accentOrange.withValues(
                  alpha: isDark ? 0.10 : 0.06,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Next: ${next.days} days',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CoinIcon(size: 18),
                          const SizedBox(width: 5),
                          Text(
                            '${formatCoins(next.coinReward)} ${coinsLabel(next.coinReward)}',
                            style: TextStyle(
                              color: AppConfig.coinTextColor(isDark),
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  StreakProgressBar(milestone: next, height: 9),
                  const SizedBox(height: 9),
                  Text(
                    '${next.progressDays} of ${next.days} days · ${next.remainingDays} remaining',
                    style: TextStyle(
                      color: AppConfig.mutedTextColor(isDark),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              summary.achievedMilestones.isEmpty
                  ? 'Milestone rewards will appear here when available.'
                  : 'All configured milestones achieved!',
              style: TextStyle(color: AppConfig.mutedTextColor(isDark)),
            ),
          if (next != null || summary.achievedMilestones.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Achievements',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            if (summary.achievedMilestones.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Your first milestone is waiting for you.',
                  style: TextStyle(color: AppConfig.mutedTextColor(isDark)),
                ),
              ),
            for (final milestone in summary.achievedMilestones)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppConfig.subtleOverlay(isDark),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppConfig.coinSurfaceColor(isDark),
                      ),
                      child: Icon(
                        Icons.emoji_events_rounded,
                        color: AppConfig.coinTextColor(isDark),
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        '${milestone.days}-day streak',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 5),
                    CoinAmountChip(amount: milestone.coinsAwarded),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _Retry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(message, textAlign: TextAlign.center),
      TextButton(onPressed: onRetry, child: const Text('Try again')),
    ],
  );
}
