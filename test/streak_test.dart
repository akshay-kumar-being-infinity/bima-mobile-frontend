import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_frontend/features/auth/providers/auth_provider.dart';
import 'package:flutter_frontend/features/auth/providers/auth_state.dart';
import 'package:flutter_frontend/features/coins/providers/coin_balance_provider.dart';
import 'package:flutter_frontend/shared/enums/auth_status.dart';
import 'package:flutter_frontend/features/quiz/data/quiz_models.dart';
import 'package:flutter_frontend/features/streak/data/streak_models.dart';
import 'package:flutter_frontend/features/streak/data/streak_celebration_store.dart';
import 'package:flutter_frontend/features/streak/data/streak_repository.dart';
import 'package:flutter_frontend/features/streak/presentation/streak_screen.dart';
import 'package:flutter_frontend/features/streak/presentation/streak_celebration.dart';
import 'package:flutter_frontend/features/streak/presentation/streak_widgets.dart';
import 'package:flutter_frontend/features/streak/providers/streak_provider.dart';

const _quizId = 'quiz-1';
const _creditedAt = '2026-12-23T13:45:00.000Z';

StreakSummary _summary({
  bool completed = false,
  String sourceQuizId = _quizId,
  String creditedAt = _creditedAt,
  String? rewardAt,
}) => StreakSummary.fromJson({
  'currentStreak': completed ? 10 : 9,
  'longestStreak': completed ? 10 : 9,
  'completedToday': completed,
  'today': '2026-12-23',
  'lastParticipationDate': completed ? '2026-12-23' : '2026-12-22',
  'todayCredit': completed
      ? {'sourceQuizId': sourceQuizId, 'creditedAt': creditedAt}
      : null,
  'achievedMilestones': [
    if (completed)
      {
        'days': 10,
        'coinsAwarded': 50,
        'achievedAt':
            rewardAt ??
            DateTime.parse(creditedAt)
                .add(const Duration(milliseconds: 402))
                .toIso8601String(),
      },
    {'days': 5, 'coinsAwarded': 20, 'achievedAt': '2026-12-18T13:45:00Z'},
  ],
  'nextMilestone': {
    'days': completed ? 50 : 10,
    'coinReward': completed ? 250 : 50,
    'progressDays': completed ? 10 : 9,
    'remainingDays': completed ? 40 : 1,
  },
});

class _FakeRepository implements StreakRepository {
  StreakSummary summary;
  bool fail = false;
  int requests = 0;
  _FakeRepository(this.summary);

  @override
  Future<StreakSummary> getSummary() async {
    requests++;
    if (fail) throw StateError('offline');
    return summary;
  }

  @override
  Future<StreakCalendar> getCalendar(String month) async =>
      StreakCalendar.fromJson({
        'month': month,
        'today': '2026-12-23',
        'days': month == '2026-12' ? ['2026-12-22', '2026-12-23'] : [],
      });
}

StreakController _controller(
  _FakeRepository repository, {
  Future<void> Function()? refreshCoins,
  StreakCelebrationStore? store,
}) => StreakController(
  userId: 'student-1',
  repository: repository,
  refreshCoins: refreshCoins ?? () async {},
  invalidateCalendar: () {},
  store: store,
);

class _SlowAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _SlowAuth() : super(const AuthState(status: AuthStatus.authenticated));
  final requests = <Completer<void>>[];

  @override
  Future<void> refreshUser() {
    final request = Completer<void>();
    requests.add(request);
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'a confirmed reward refreshes balance after an older request finishes',
    () async {
      final auth = _SlowAuth();
      final container = ProviderContainer(
        overrides: [authProvider.overrideWith((ref) => auth)],
      );
      addTearDown(container.dispose);
      final coins = container.read(coinBalanceControllerProvider);
      final original = coins.refresh();
      final afterReward = coins.refreshAfterReward();
      expect(auth.requests, hasLength(1));
      auth.requests.first.complete();
      await original;
      await Future<void>.delayed(Duration.zero);
      expect(auth.requests, hasLength(2));
      auth.requests.last.complete();
      await afterReward;
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('streak details fit a narrow phone (${brightness.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _FakeRepository(_summary(completed: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith((ref) => _controller(repository)),
            streakCalendarProvider.overrideWith(
              (ref, month) => repository.getCalendar(month),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const StreakScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final currentLabel = tester.getTopLeft(find.text('Current streak'));
      final longestLabel = tester.getTopLeft(find.text('Longest streak'));
      expect(currentLabel.dy, closeTo(longestLabel.dy, 1));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('streak-summary-card')))
            .height,
        lessThan(260),
      );
      await tester.scrollUntilVisible(
        find.text('Next: 50 days'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('only streak-enabled restricted quizzes display the badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StreakEligibilityBadge(visibility: 'PUBLIC', streakEnabled: true),
              StreakEligibilityBadge(
                visibility: 'PUBLIC',
                streakEnabled: false,
              ),
              StreakEligibilityBadge(
                visibility: 'RESTRICTED',
                streakEnabled: true,
              ),
              StreakEligibilityBadge(
                visibility: 'RESTRICTED',
                streakEnabled: false,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Counts toward streak'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'compact streak card updates on a narrow phone (${brightness.name})',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final repository = _FakeRepository(_summary());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakProvider.overrideWith((ref) => _controller(repository)),
              streakCalendarProvider.overrideWith(
                (ref, month) => repository.getCalendar(month),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(20),
                  child: StreakIndicator(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('9 day streak'), findsOneWidget);
        expect(find.text('Due today'), findsOneWidget);
        // The test font is unusually wide. Keep enough room for wrapping,
        // while ensuring the card does not expand to fill the screen.
        expect(
          tester.getSize(find.byType(StreakIndicator)).height,
          lessThan(340),
        );
        expect(
          find.bySemanticsLabel('2026-12-22, participated'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('2026-12-23, no participation, today'),
          findsOneWidget,
        );

        repository.summary = _summary(completed: true);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(StreakIndicator)),
          listen: false,
        );
        await container.read(streakProvider.notifier).refresh();
        await tester.pumpAndSettle();
        expect(find.text('10 day streak'), findsOneWidget);
        expect(find.text('Saved today'), findsOneWidget);
        expect(
          find.bySemanticsLabel('2026-12-23, participated, today'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('celebration fits a narrow phone (${brightness.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _FakeRepository(_summary(completed: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith((ref) => _controller(repository)),
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const Scaffold(
              body: StreakHomeCelebration(child: Text('Home')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StreakCelebrationSheet), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StreakHomeCelebration)),
        listen: false,
      );
      container.read(streakProvider.notifier).requestHomeCelebration(_quizId);
      await tester.pumpAndSettle();
      expect(find.byType(StreakCelebrationSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('OK'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(StreakCelebrationSheet), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('weekly view includes completed days from the previous month', (
    tester,
  ) async {
    final original = _summary(completed: true);
    final today = DateTime.utc(2027, 1, 1);
    final repository = _FakeRepository(
      StreakSummary(
        currentStreak: original.currentStreak,
        longestStreak: original.longestStreak,
        completedToday: true,
        lastParticipationDate: today,
        today: today,
        todayCredit: original.todayCredit,
        achievedMilestones: original.achievedMilestones,
        nextMilestone: original.nextMilestone,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          streakProvider.overrideWith((ref) => _controller(repository)),
          streakCalendarProvider.overrideWith(
            (ref, month) async => StreakCalendar(
              month: month,
              today: today,
              days: month == '2026-12'
                  ? {DateTime.utc(2026, 12, 28), DateTime.utc(2026, 12, 31)}
                  : {today},
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: StreakIndicator())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2026-12-28, participated'), findsOneWidget);
    expect(find.bySemanticsLabel('2026-12-31, participated'), findsOneWidget);
    expect(
      find.bySemanticsLabel('2027-01-01, participated, today'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('2027-01-02, upcoming'), findsOneWidget);
  });

  testWidgets('celebration respects reduced motion', (tester) async {
    final repository = _FakeRepository(_summary(completed: true));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          streakProvider.overrideWith((ref) => _controller(repository)),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(
            body: StreakHomeCelebration(child: Text('Home')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StreakHomeCelebration)),
      listen: false,
    );
    container.read(streakProvider.notifier).requestHomeCelebration(_quizId);
    await tester.pumpAndSettle();
    expect(find.byType(StreakCelebrationSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(StreakCelebrationSheet),
        matching: find.text('10-day milestone'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('quiz eligibility follows explicit backend configuration', () {
    MyQuizSummary quiz(String visibility, {bool? enabled}) =>
        MyQuizSummary.fromJson({
          'id': 'quiz',
          'title': 'Quiz',
          'scheduledStartTime': '2026-12-23T13:30:00Z',
          'visibility': visibility,
          'streakEnabled': ?enabled,
        });

    expect(quiz('RESTRICTED', enabled: true).streakEnabled, isTrue);
    expect(quiz('PUBLIC', enabled: false).streakEnabled, isFalse);
    expect(quiz('PUBLIC').streakEnabled, isFalse);
  });

  test('calendar date parsing preserves the server date and historical reward amounts', () {
    final summary = _summary(completed: true);
    expect(summary.today, DateTime.utc(2026, 12, 23));
    expect(summary.creditedBy('quiz-2'), isFalse);
    expect(summary.milestonesEarnedIn('quiz-2'), isEmpty);
    expect(summary.milestonesEarnedIn(_quizId).single.coinsAwarded, 50);
    expect(summary.nextMilestone?.remainingDays, 40);
  });

  testWidgets(
    'completion polling recovers from network errors and refreshes coins once for a new reward',
    (tester) async {
      final repository = _FakeRepository(_summary());
      var coinRefreshes = 0;
      final controller = _controller(
        repository,
        refreshCoins: () async {
          coinRefreshes++;
        },
      );
      var latest = const StreakState();
      final removeListener = controller.addListener((state) => latest = state);
      await tester.pump();
      coinRefreshes = 0; // Ignore initial synchronization of existing rewards.

      repository.fail = true;
      controller.checkQuizCompletion(_quizId);
      await tester.pump();
      expect(latest.pendingQuizId, _quizId);
      expect(latest.summary.hasError, isTrue);
      // The student returns from quiz 1, then quiz 2, while the backend is
      // still processing the first. The credited source must win.
      controller.requestHomeCelebration(_quizId);
      controller.requestHomeCelebration('quiz-2');
      await tester.pump();
      expect(latest.homeCelebration, isNull);

      repository.fail = false;
      repository.summary = _summary(completed: true);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(latest.summary.valueOrNull?.creditedBy(_quizId), isTrue);
      expect(latest.pendingQuizId, isNull);
      expect(coinRefreshes, 1);
      expect(latest.homeCelebration?.summary.creditedBy(_quizId), isTrue);
      final celebration = controller.beginHomeCelebration()!;
      expect(celebration.summary.creditedBy(_quizId), isTrue);
      expect(controller.beginHomeCelebration(), isNull);
      controller.completeHomeCelebration(celebration, animate: false);
      expect(controller.beginHomeCelebration(), isNull);

      controller.requestHomeCelebration('quiz-2');
      await tester.pump();
      expect(latest.pendingQuizId, isNull);
      expect(coinRefreshes, 1);
      removeListener();
      controller.dispose();
    },
  );

  testWidgets(
    'Home celebrates only after the credited quiz requests a return',
    (tester) async {
      final repository = _FakeRepository(_summary(completed: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith((ref) => _controller(repository)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: StreakHomeCelebration(child: Text('Home'))),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(StreakCelebrationSheet);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StreakHomeCelebration)),
        listen: false,
      );
      final controller = container.read(streakProvider.notifier);
      expect(sheet, findsNothing);

      controller.requestHomeCelebration('quiz-2');
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);

      controller.requestHomeCelebration(_quizId);
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(find.text('Streak secured!'), findsOneWidget);
      expect(find.text('Milestone unlocked!'), findsOneWidget);
      expect(find.text('10-day milestone'), findsOneWidget);
      expect(find.text('5-day milestone'), findsNothing);
      expect(find.text('+50'), findsOneWidget);
      await tester.ensureVisible(find.text('OK'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);

      controller.requestHomeCelebration(_quizId);
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    },
  );

  testWidgets(
    'a delayed credit can celebrate after the bounded quiz poll ends',
    (tester) async {
      final repository = _FakeRepository(_summary());
      final controller = _controller(repository);
      var latest = const StreakState();
      final removeListener = controller.addListener((state) => latest = state);
      await tester.pump();
      controller.requestHomeCelebration(_quizId);
      await tester.pump();
      for (var attempt = 0; attempt < 18; attempt++) {
        await tester.pump(const Duration(seconds: 10));
      }
      expect(latest.pendingQuizId, isNull);
      expect(latest.homeCelebration, isNull);

      repository.summary = _summary(completed: true);
      await controller.refresh();
      await tester.pump();
      expect(latest.homeCelebration?.summary.creditedBy(_quizId), isTrue);
      final celebration = controller.beginHomeCelebration()!;
      expect(celebration.summary.creditedBy(_quizId), isTrue);
      controller.completeHomeCelebration(celebration, animate: false);
      removeListener();
      controller.dispose();
    },
  );

  testWidgets(
    'a failed presentation leaves the actual credit available for retry',
    (tester) async {
      final repository = _FakeRepository(_summary(completed: true));
      final controller = _controller(repository);
      await controller.refresh();
      controller.requestHomeCelebration(_quizId);
      final first = controller.beginHomeCelebration()!;
      expect(controller.beginHomeCelebration(), isNull);
      controller.releaseHomeCelebration(first);
      expect(controller.beginHomeCelebration()?.creditKey, first.creditKey);
      controller.completeHomeCelebration(first, animate: false);
      expect(controller.beginHomeCelebration(), isNull);

      // A manually created test credit on the same IST date is a new credit,
      // but the already awarded milestone stays attached to its earlier credit.
      repository.summary = _summary(
        completed: true,
        sourceQuizId: 'another-quiz',
        creditedAt: '2026-12-23T14:00:00Z',
        rewardAt: _creditedAt,
      );
      controller.requestHomeCelebration('another-quiz');
      await controller.refresh();
      final second = controller.beginHomeCelebration()!;
      expect(second.creditKey, isNot(first.creditKey));
      expect(second.unlockedMilestone, isNull);
      controller.completeHomeCelebration(second, animate: false);
      controller.dispose();
    },
  );

  test(
    'pending visits and acknowledged credit survive a controller restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = StreakCelebrationStore('student-1');
      final repository = _FakeRepository(_summary());
      var controller = _controller(repository, store: store);
      await controller.refresh();
      controller.checkQuizCompletion(_quizId);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect((await store.load()).pending, contains(_quizId));
      controller.dispose();

      repository.summary = _summary(completed: true);
      controller = _controller(repository, store: store);
      await controller.refresh();
      final event = controller.beginHomeCelebration()!;
      expect(event.summary.creditedBy(_quizId), isTrue);
      controller.completeHomeCelebration(event, animate: false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect((await store.load()).consumed, event.creditKey);
      controller.dispose();

      controller = _controller(repository, store: store);
      await controller.refresh();
      controller.requestHomeCelebration(_quizId);
      expect(controller.beginHomeCelebration(), isNull);
      controller.dispose();
    },
  );

  testWidgets(
    'Home scrolls before revealing new streak, milestone progress and today tick',
    (tester) async {
      final repository = _FakeRepository(_summary());
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final controller = _controller(repository);
      var scrolled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith((ref) => controller),
            streakCalendarProvider.overrideWith(
              (ref, month) => repository.getCalendar(month),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    StreakHomeCelebration(
                      onDismissed: () async {
                        scroll.jumpTo(0);
                        scrolled = true;
                      },
                      child: const StreakIndicator(isHome: true),
                    ),
                    const SizedBox(height: 1200),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      scroll.jumpTo(400);
      await tester.pump();
      controller.requestHomeCelebration(_quizId);
      repository.summary = _summary(completed: true);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.byType(StreakCelebrationSheet), findsOneWidget);
      expect(scrolled, isFalse);
      final card = find.byType(StreakIndicator, skipOffstage: false);
      expect(
        find.descendant(
          of: card,
          matching: find.text('9 day streak', skipOffstage: false),
        ),
        findsOneWidget,
      );
      expect(find.text('Milestone unlocked!'), findsOneWidget);

      await tester.ensureVisible(find.text('OK'));
      await tester.tap(find.text('OK'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(scrolled, isTrue);
      expect(scroll.offset, 0);
      expect(find.text('10-day milestone unlocked!'), findsOneWidget);
      expect(
        find.bySemanticsLabel('2026-12-23, participated, today'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('10 day streak'), findsOneWidget);
      expect(find.text('40 days to 50-day goal'), findsOneWidget);
      expect(find.byType(StreakCelebrationSheet), findsNothing);
    },
  );

  test(
    'rewards recorded a fraction of a second after credit are recognized',
    () {
      final summary = _summary(
        completed: true,
        creditedAt: '2026-12-23T10:05:49.799Z',
        rewardAt: '2026-12-23T10:05:50.201Z',
      );
      expect(summary.milestonesEarnedIn(_quizId).single.coinsAwarded, 50);

      final oldReward = _summary(
        completed: true,
        creditedAt: '2026-12-23T10:05:49.799Z',
        rewardAt: '2026-12-23T10:00:00Z',
      );
      expect(oldReward.milestonesEarnedIn(_quizId), isEmpty);
      final outsideTransaction = _summary(
        completed: true,
        creditedAt: '2026-12-23T10:05:49.799Z',
        rewardAt: '2026-12-23T10:06:10.000Z',
      );
      expect(outsideTransaction.milestonesEarnedIn(_quizId), isEmpty);
    },
  );

  test(
    'recovers a missed milestone after an earlier daily acknowledgement',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = StreakCelebrationStore('student-1');
      final repository = _FakeRepository(_summary(completed: true));
      final credit = repository.summary.todayCredit!;
      // The older app acknowledged only the daily popup for this credit.
      await store.save({}, credit.key);

      var controller = _controller(repository, store: store);
      await controller.refresh();
      final recovered = controller.beginHomeCelebration()!;
      expect(recovered.milestoneFollowup, isTrue);
      expect(recovered.unlockedMilestone?.coinReward, 50);
      controller.completeHomeCelebration(recovered, animate: false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect((await store.load()).milestone, credit.key);
      controller.dispose();

      controller = _controller(repository, store: store);
      await controller.refresh();
      expect(controller.beginHomeCelebration(), isNull);
      controller.dispose();
    },
  );

  testWidgets(
    'instant confirmation transitions to the dedicated milestone sheet',
    (tester) async {
      final repository = _FakeRepository(_summary());
      final controller = _controller(repository);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [streakProvider.overrideWith((ref) => controller)],
          child: const MaterialApp(
            home: Scaffold(body: StreakHomeCelebration(child: Text('Home'))),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.requestHomeCelebration(
        _quizId,
        expedite: true,
        showConfirmation: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(StreakConfirmationSheet), findsOneWidget);
      expect(find.text('Securing your streak…'), findsOneWidget);
      expect(find.byType(MilestoneCelebrationSheet), findsNothing);

      repository.summary = _summary(completed: true);
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pumpAndSettle();
      expect(find.byType(StreakConfirmationSheet), findsNothing);
      expect(find.byType(MilestoneCelebrationSheet), findsOneWidget);
      expect(find.text('Milestone unlocked!'), findsOneWidget);
      expect(find.text('10-day milestone'), findsOneWidget);
      expect(find.text('BI COINS REWARDED'), findsOneWidget);
      expect(find.text('+50'), findsOneWidget);
      await tester.ensureVisible(find.text('OK'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(StreakCelebrationSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a previously paid milestone uses the ordinary daily celebration',
    (tester) async {
      final repository = _FakeRepository(
        _summary(completed: true, rewardAt: '2026-12-23T13:40:00Z'),
      );
      final controller = _controller(repository);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [streakProvider.overrideWith((ref) => controller)],
          child: const MaterialApp(
            home: Scaffold(body: StreakHomeCelebration(child: Text('Home'))),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.requestHomeCelebration(_quizId);
      await tester.pumpAndSettle();
      expect(find.text('Streak secured!'), findsOneWidget);
      expect(find.byType(MilestoneCelebrationSheet), findsNothing);
      expect(find.text('+50'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'details render IST participation, calendar navigation and progress',
    (tester) async {
      final repository = _FakeRepository(_summary(completed: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith((ref) => _controller(repository)),
            streakCalendarProvider.overrideWith(
              (ref, month) => repository.getCalendar(month),
            ),
          ],
          child: const MaterialApp(home: StreakScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('10'), findsWidgets);
      expect(find.text('December 2026'), findsOneWidget);
      expect(
        find.bySemanticsLabel('23 December 2026, participated, today'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Next: 50 days'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('10 of 50 days · 40 remaining'), findsOneWidget);
    },
  );
}
