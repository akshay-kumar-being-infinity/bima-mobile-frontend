import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/enums/auth_status.dart';
import '../../auth/providers/auth_provider.dart';
import '../../coins/providers/coin_balance_provider.dart';
import '../data/streak_celebration_store.dart';
import '../data/streak_models.dart';
import '../data/streak_repository.dart';

final streakRepositoryProvider = Provider<StreakRepository>(
  (ref) => StreakRepository(),
);

final _streakUserProvider = Provider<String?>((ref) {
  return ref.watch(
    authProvider.select(
      (state) =>
          state.status == AuthStatus.authenticated ? state.user?.id : null,
    ),
  );
});

final streakCalendarProvider = FutureProvider.autoDispose
    .family<StreakCalendar, String>((ref, month) {
      final userId = ref.watch(_streakUserProvider);
      if (userId == null) throw StateError('Sign in to view your streak.');
      return ref.watch(streakRepositoryProvider).getCalendar(month);
    });

final streakProvider = StateNotifierProvider<StreakController, StreakState>((
  ref,
) {
  final userId = ref.watch(_streakUserProvider);
  return StreakController(
    userId: userId,
    repository: ref.watch(streakRepositoryProvider),
    refreshCoins: () =>
        ref.read(coinBalanceControllerProvider).refreshAfterReward(),
    invalidateCalendar: () => ref.invalidate(streakCalendarProvider),
    store: userId == null ? null : StreakCelebrationStore(userId),
  );
});

/// The server-confirmed results event and its pre-credit Home progress.
/// The older values are for the Home animation only; the details API remains
/// the source of truth throughout the celebration.
class StreakCelebration {
  final StreakSummary summary;
  final int previousStreak;
  final NextMilestone? previousMilestone;
  final NextMilestone? unlockedMilestone;
  final bool milestoneFollowup;

  const StreakCelebration({
    required this.summary,
    required this.previousStreak,
    required this.previousMilestone,
    required this.unlockedMilestone,
    this.milestoneFollowup = false,
  });

  factory StreakCelebration.fromSummary(
    StreakSummary summary,
    StreakSummary? previous, {
    bool milestoneFollowup = false,
  }) {
    final previousStreak = milestoneFollowup
        ? summary.currentStreak
        : previous?.today == summary.today && previous?.completedToday == false
        ? previous!.currentStreak
        : math.max(0, summary.currentStreak - 1);
    final rewards = summary.milestonesEarnedIn(
      summary.todayCredit!.sourceQuizId!,
    );
    final reward = rewards.isEmpty ? null : rewards.first;
    final next = summary.nextMilestone;

    NextMilestone? previousMilestone;
    NextMilestone? unlockedMilestone;

    // Finish the milestone that was just earned before revealing the next
    // threshold. Otherwise the bar would visually move backwards at 10/10.
    if (reward != null) {
      final daysBefore = math.min(previousStreak, reward.days);
      previousMilestone = NextMilestone(
        days: reward.days,
        coinReward: reward.coinsAwarded,
        progressDays: daysBefore,
        remainingDays: math.max(0, reward.days - daysBefore),
      );
      unlockedMilestone = NextMilestone(
        days: reward.days,
        coinReward: reward.coinsAwarded,
        progressDays: reward.days,
        remainingDays: 0,
      );
    } else if (next != null) {
      final daysBefore = math.min(previousStreak, next.days);
      previousMilestone = NextMilestone(
        days: next.days,
        coinReward: next.coinReward,
        progressDays: daysBefore,
        remainingDays: math.max(0, next.days - daysBefore),
      );
    }

    return StreakCelebration(
      summary: summary,
      previousStreak: previousStreak,
      previousMilestone: previousMilestone,
      unlockedMilestone: unlockedMilestone,
      milestoneFollowup: milestoneFollowup,
    );
  }

  String get creditKey => summary.todayCredit!.key;
  String get quizId => summary.todayCredit!.sourceQuizId!;
}

class StreakState {
  final AsyncValue<StreakSummary> summary;
  final String? pendingQuizId;
  final String? confirmationQuizId;
  final StreakCelebration? homeCelebration;
  final bool revealingHome;

  const StreakState({
    this.summary = const AsyncLoading(),
    this.pendingQuizId,
    this.confirmationQuizId,
    this.homeCelebration,
    this.revealingHome = false,
  });
}

/// Session-scoped streak data. The user's pending results visits survive
/// route changes, delayed workers and app restarts. A celebration is only
/// consumed when its Home popup has actually been dismissed.
class StreakController extends StateNotifier<StreakState> {
  StreakController({
    required this._userId,
    required this._repository,
    required this._refreshCoins,
    required this._invalidateCalendar,
    this._store,
  }) : super(const StreakState()) {
    _restored = _restore();
    unawaited(refresh());
  }

  final String? _userId;
  final StreakRepository _repository;
  final Future<void> Function() _refreshCoins;
  final void Function() _invalidateCalendar;
  final StreakCelebrationStore? _store;
  late final Future<void> _restored;
  Future<void> _saveQueue = Future.value();
  Future<void>? _inFlight;
  Timer? _pollTimer;
  Timer? _revealTimer;
  int _checkGeneration = 0;
  String? _consumedCreditKey;
  String? _acknowledgedMilestoneKey;
  String? _presentingCreditKey;
  final Set<String> _resultsQuizIds = {};
  final Map<String, StreakSummary> _beforeResults = {};

  Future<void> _restore() async {
    try {
      final saved = await _store?.load().timeout(const Duration(seconds: 2));
      if (!mounted || saved == null) return;
      _resultsQuizIds.addAll(saved.pending);
      _consumedCreditKey = saved.consumed;
      _acknowledgedMilestoneKey = saved.milestone;
    } catch (_) {
      // Local preferences are a convenience; the backend still decides
      // credit and reward eligibility if storage is unavailable.
    }
  }

  void _persist() {
    final store = _store;
    if (store == null) return;
    _saveQueue = _saveQueue
        .then((_) async {
          await _restored;
          await store.save(
            Set.of(_resultsQuizIds),
            _consumedCreditKey,
            milestone: _acknowledgedMilestoneKey,
          );
        })
        .catchError((Object _) {});
  }

  Future<void> refresh() {
    if (!mounted || _userId == null) return Future.value();
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  Future<void> _fetch() async {
    await _restored;
    if (!mounted) return;
    final previous = state.summary.valueOrNull;
    try {
      final summary = await _repository.getSummary();
      if (!mounted) return;

      final ready = _readyForHome(summary, previous: previous);
      state = StreakState(
        summary: AsyncData(summary),
        pendingQuizId: state.pendingQuizId,
        confirmationQuizId: ready != null || summary.completedToday
            ? null
            : state.confirmationQuizId,
        homeCelebration: ready,
        revealingHome: state.revealingHome,
      );

      if (previous?.today != summary.today ||
          previous?.lastParticipationDate != summary.lastParticipationDate ||
          previous?.currentStreak != summary.currentStreak ||
          state.pendingQuizId != null) {
        _invalidateCalendar();
      }

      final previousRewards =
          previous?.achievedMilestones.map((reward) => reward.days).toSet() ??
          <int>{};
      if (summary.achievedMilestones.any(
        (reward) => !previousRewards.contains(reward.days),
      )) {
        await _refreshCoins();
      }
    } catch (error, stackTrace) {
      if (!mounted) return;
      state = StreakState(
        summary: AsyncError<StreakSummary>(
          error,
          stackTrace,
        ).copyWithPrevious(state.summary),
        pendingQuizId: state.pendingQuizId,
        confirmationQuizId: state.confirmationQuizId,
        homeCelebration: state.homeCelebration,
        revealingHome: state.revealingHome,
      );
    }
  }

  StreakCelebration? _readyForHome(
    StreakSummary? summary, {
    StreakSummary? previous,
  }) {
    // Preserve the precise snapshot shown by a live popup or its reveal,
    // even if another summary refresh arrives during the animation.
    final existing = state.homeCelebration;
    if (existing != null &&
        (_presentingCreditKey != null || state.revealingHome)) {
      return existing;
    }
    final credit = summary?.todayCredit;
    if (summary == null ||
        !summary.completedToday ||
        credit == null ||
        credit.sourceQuizId == null) {
      return null;
    }
    if (_consumedCreditKey == credit.key) {
      // Older versions acknowledged the daily popup even when a reward
      // timestamp differed from the credit. Recover that missed reward
      // once, without incrementing today's streak a second time.
      final rewards = summary.milestonesEarnedIn(credit.sourceQuizId!);
      if (rewards.isEmpty || _acknowledgedMilestoneKey == credit.key) {
        return null;
      }
      if (rewards.every(
        (reward) => reward.achievedAt.isAtSameMomentAs(credit.creditedAt),
      )) {
        // The previous popup recognized rewards whose timestamps matched.
        _acknowledgedMilestoneKey = credit.key;
        _persist();
        return null;
      }
      if (existing?.creditKey == credit.key) return existing;
      return StreakCelebration.fromSummary(
        summary,
        null,
        milestoneFollowup: true,
      );
    }

    if (!_resultsQuizIds.contains(credit.sourceQuizId)) return null;
    if (existing?.creditKey == credit.key) return existing;
    return StreakCelebration.fromSummary(
      summary,
      _beforeResults[credit.sourceQuizId] ?? previous,
    );
  }

  /// A result visit is recorded on entry, and again on any exit. Home alone
  /// presents it, so even an immediate route replacement cannot lose credit.
  void requestHomeCelebration(
    String quizId, {
    bool expedite = false,
    bool showConfirmation = false,
  }) {
    if (!mounted || _userId == null) return;
    final summary = state.summary.valueOrNull;
    if (showConfirmation &&
        summary?.completedToday == false &&
        state.homeCelebration == null) {
      state = StreakState(
        summary: state.summary,
        pendingQuizId: state.pendingQuizId,
        confirmationQuizId: quizId,
        revealingHome: state.revealingHome,
      );
    }
    checkQuizCompletion(quizId, expedite: expedite);
  }

  void dismissHomeConfirmation(String quizId) {
    if (!mounted || state.confirmationQuizId != quizId) return;
    state = StreakState(
      summary: state.summary,
      pendingQuizId: state.pendingQuizId,
      homeCelebration: state.homeCelebration,
      revealingHome: state.revealingHome,
    );
  }

  void checkQuizCompletion(
    String quizId, {
    Duration initialDelay = Duration.zero,
    bool expedite = false,
  }) {
    if (!mounted || _userId == null) return;

    final summary = state.summary.valueOrNull;
    if (_resultsQuizIds.add(quizId)) {
      if (summary != null && !summary.completedToday) {
        _beforeResults[quizId] = summary;
      }
      _persist();
    }

    final ready = _readyForHome(summary);
    if (ready != null && ready != state.homeCelebration) {
      state = StreakState(
        summary: state.summary,
        pendingQuizId: state.pendingQuizId,
        homeCelebration: ready,
        revealingHome: state.revealingHome,
      );
    }

    if (state.pendingQuizId == quizId && !expedite) return;
    if (summary?.creditedBy(quizId) == true) {
      // A cached credit can already be acknowledged. Confirm the latest
      // server state on each results visit before deciding it is a replay.
      unawaited(refresh());
      return;
    }

    _pollTimer?.cancel();
    final generation = ++_checkGeneration;
    state = StreakState(
      summary: state.summary,
      pendingQuizId: quizId,
      confirmationQuizId: state.confirmationQuizId,
      homeCelebration: state.homeCelebration,
      revealingHome: state.revealingHome,
    );

    if (!expedite && initialDelay > Duration.zero) {
      _pollTimer = Timer(initialDelay, () => unawaited(_check(generation, 0)));
    } else {
      unawaited(_check(generation, 0));
    }
  }

  Future<void> _check(int generation, int attempt) async {
    await refresh();
    if (!mounted || generation != _checkGeneration) return;
    final summary = state.summary;
    if ((!summary.hasError && summary.valueOrNull?.completedToday == true) ||
        attempt >= 16) {
      state = StreakState(
        summary: summary,
        homeCelebration: state.homeCelebration,
        revealingHome: state.revealingHome,
      );
      return;
    }
    _pollTimer = Timer(
      attempt < 5
          ? const Duration(milliseconds: 750)
          : Duration(seconds: attempt < 9 ? 2 : 10),
      () => unawaited(_check(generation, attempt + 1)),
    );
  }

  /// Reserve without consuming. A failed modal push can safely retry.
  StreakCelebration? beginHomeCelebration() {
    final ready = state.homeCelebration;
    if (ready == null || _presentingCreditKey != null || state.revealingHome) {
      return null;
    }
    _presentingCreditKey = ready.creditKey;
    return ready;
  }

  void releaseHomeCelebration(StreakCelebration celebration) {
    if (_presentingCreditKey == celebration.creditKey) {
      _presentingCreditKey = null;
    }
  }

  /// Called after the popup closes and Home is scrolled into view.
  void completeHomeCelebration(
    StreakCelebration celebration, {
    required bool animate,
  }) {
    if (!mounted || _presentingCreditKey != celebration.creditKey) return;
    _presentingCreditKey = null;
    _consumedCreditKey = celebration.creditKey;
    if (celebration.unlockedMilestone != null) {
      _acknowledgedMilestoneKey = celebration.creditKey;
    }
    _resultsQuizIds.remove(celebration.quizId);
    _beforeResults.remove(celebration.quizId);
    _persist();
    _revealTimer?.cancel();

    state = StreakState(
      summary: state.summary,
      pendingQuizId: state.pendingQuizId,
      homeCelebration: animate ? celebration : null,
      revealingHome: animate,
    );

    if (animate) {
      _revealTimer = Timer(const Duration(milliseconds: 1100), () {
        if (!mounted) return;
        state = StreakState(
          summary: state.summary,
          pendingQuizId: state.pendingQuizId,
        );
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _revealTimer?.cancel();
    super.dispose();
  }
}
