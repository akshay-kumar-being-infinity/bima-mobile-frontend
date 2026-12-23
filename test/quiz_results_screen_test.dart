import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_frontend/core/navigation/route_observer.dart';
import 'package:flutter_frontend/features/home/presentation/home_screen.dart';
import 'package:flutter_frontend/features/auth/data/auth_models.dart';
import 'package:flutter_frontend/features/auth/providers/auth_provider.dart';
import 'package:flutter_frontend/features/auth/providers/auth_state.dart';
import 'package:flutter_frontend/shared/enums/auth_status.dart';
import 'package:flutter_frontend/features/quiz/data/quiz_models.dart';
import 'package:flutter_frontend/features/quiz/data/quiz_repository.dart';
import 'package:flutter_frontend/features/quiz/presentation/quiz_results_screen.dart';
import 'package:flutter_frontend/features/quiz/providers/quiz_providers.dart';
import 'package:flutter_frontend/features/streak/data/streak_models.dart';
import 'package:flutter_frontend/features/streak/data/streak_repository.dart';
import 'package:flutter_frontend/features/streak/presentation/streak_celebration.dart';
import 'package:flutter_frontend/features/streak/presentation/streak_widgets.dart';
import 'package:flutter_frontend/features/streak/providers/streak_provider.dart';

const _quizId = 'quiz-1';

/// Never called: the results screen only reads the state the test sets.
/// (The real repository talks to Firebase as soon as it's created.)
class _NoRepository implements QuizRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A finished quiz, without a socket.
class _FinishedQuiz extends QuizRuntimeController {
  final bool acceptedAnswer;

  _FinishedQuiz(QuizRuntimeState finished, {this.acceptedAnswer = false})
    : super(_quizId, _NoRepository()) {
    state = finished;
    if (acceptedAnswer) setStreakEligibility(true);
  }

  @override
  bool get hasAcceptedAnswer => acceptedAnswer;
}

/// A signed-in student. The real AuthNotifier talks to Firebase as soon as
/// it's created.
class _SignedIn extends StateNotifier<AuthState> implements AuthNotifier {
  _SignedIn(UserModel user)
    : super(AuthState(status: AuthStatus.authenticated, user: user));

  @override
  Future<void> refreshUser() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _student = UserModel.fromJson({
  'id': 'user-1',
  'firebaseUid': 'firebase-1',
  'email': 'student@example.com',
  'phone': null,
  'fullName': 'Test Student',
  'gender': 'Female',
  'collegeName': 'Test College',
  'rollNumber': 'R-001',
  'role': 'STUDENT',
  'approved': true,
  'blocked': false,
});

QuizRuntimeState _finished({
  int coins = 42,
  int? balance = 1250,
  RuntimeState? runtime,
}) => QuizRuntimeState(
  connectionStatus: SocketConnectionStatus.connected,
  runtime: runtime,
  leaderboard: const [
    LeaderboardEntry(
      rank: 1,
      userId: 'user-1',
      fullName: 'Test Student',
      profileImage: null,
      totalScore: 2384,
    ),
  ],
  myFinalResult: FinalResult(
    rank: 1,
    totalScore: 2384,
    totalParticipants: 1,
    coinsEarned: coins,
    coinBalance: balance,
  ),
  totalParticipants: 1,
);

class _StreakRepository implements StreakRepository {
  bool completed = false;

  @override
  Future<StreakSummary> getSummary() async => StreakSummary.fromJson({
    'currentStreak': completed ? 10 : 9,
    'longestStreak': completed ? 10 : 9,
    'completedToday': completed,
    'today': '2026-12-23',
    'lastParticipationDate': completed ? '2026-12-23' : '2026-12-22',
    'todayCredit': completed
        ? {'sourceQuizId': _quizId, 'creditedAt': '2026-12-23T13:45:00Z'}
        : null,
    'achievedMilestones': [
      if (completed)
        {
          'days': 10,
          'coinsAwarded': 50,
          'achievedAt': '2026-12-23T13:45:00.402Z',
        },
    ],
    'nextMilestone': {
      'days': completed ? 50 : 10,
      'coinReward': completed ? 250 : 50,
      'progressDays': completed ? 10 : 9,
      'remainingDays': completed ? 40 : 1,
    },
  });

  @override
  Future<StreakCalendar> getCalendar(String month) async => StreakCalendar(
    month: month,
    today: DateTime.utc(2026, 12, 23),
    days: {
      for (var day = 14; day <= (completed ? 23 : 22); day++)
        DateTime.utc(2026, 12, day),
    },
  );
}

/// Shows the results screen on a phone of [size] (in points) with the given
/// safe-area insets, plays the whole reveal (podium, result card, then the
/// coins card) and returns any layout overflow that ran off the bottom.
///
/// Sideways overflows are left out on purpose: the test font draws every
/// letter as a wide square, so text-heavy rows of the existing screen
/// overflow sideways here but fit on a real iPhone. The coin widgets'
/// widths are tested at 320pt in quiz_coins_test.dart.
Future<List<String>> _showResults(
  WidgetTester tester, {
  required Size size,
  required double top,
  required double bottom,
  required QuizRuntimeState state,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(tester.view.reset);

  final overflows = <String>[];
  final reportError = FlutterError.onError;
  FlutterError.onError = (details) {
    final message = details.exceptionAsString();
    if (!message.contains('overflowed')) return reportError?.call(details);
    if (message.contains('on the bottom')) overflows.add(message);
  };

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _SignedIn(_student)),
        quizRuntimeControllerProvider(_quizId)
            .overrideWith((ref) => _FinishedQuiz(state)),
        streakProvider.overrideWith(
          (ref) => StreakController(
            userId: _student.id,
            repository: _StreakRepository()..completed = true,
            refreshCoins: () async {},
            invalidateCalendar: () {},
          ),
        ),
      ],
      child: const MaterialApp(home: QuizResultsScreen(quizId: _quizId)),
    ),
  );

  // The reveal takes about 5s. The confetti never settles, so step through.
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }

  FlutterError.onError = reportError;
  return overflows;
}

void main() {
  for (final (
        confirmedBeforeReturn,
        nativeBack,
        replaceRoute,
        expectConfirmation,
      )
      in [
        (true, false, false, false),
        (false, false, false, false),
        (false, true, false, false),
        (false, false, true, false),
        (false, false, false, true),
      ]) {
    testWidgets(
      '${replaceRoute
          ? 'Route replacement'
          : nativeBack
          ? 'Native back'
          : 'Back to Home'} presents streak and milestone once (${expectConfirmation
          ? 'instant confirmation'
          : confirmedBeforeReturn
          ? 'already credited'
          : 'delayed credit'})',
      (tester) async {
        final repository = _StreakRepository();
        final controller = StreakController(
          userId: _student.id,
          repository: repository,
          refreshCoins: () async {},
          invalidateCalendar: () {},
        );
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/results',
              builder: (_, _) => const QuizResultsScreen(quizId: _quizId),
            ),
            GoRoute(
              path: '/home',
              builder: (_, _) => const Scaffold(
                body: StreakHomeCelebration(child: Text('Home')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        final finished = _finished(
          runtime: RuntimeState(
            phase: QuizPhase.results,
            remainingTimeMs: 5000,
            phaseStartedAt: null,
            phaseEndsAt: null,
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => _SignedIn(_student)),
              quizRuntimeControllerProvider(_quizId).overrideWith(
                (ref) =>
                    _FinishedQuiz(finished, acceptedAnswer: expectConfirmation),
              ),
              streakProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        router.push<void>('/results');
        for (var i = 0; i < (nativeBack || replaceRoute ? 3 : 40); i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        if (confirmedBeforeReturn) {
          repository.completed = true;
          await controller.refresh();
          await tester.pump();
        }
        expect(find.byType(StreakCelebrationSheet), findsNothing);
        if (replaceRoute) {
          router.go('/home');
        } else if (nativeBack) {
          router.pop();
        } else {
          await tester.tap(find.text('Back to Home'));
        }
        if (expectConfirmation) {
          final container = ProviderScope.containerOf(
            tester.element(find.byType(StreakHomeCelebration, skipOffstage: false)),
            listen: false,
          );
          expect(container.read(streakProvider).confirmationQuizId, _quizId);
          for (var i = 0; i < 7; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.byType(StreakConfirmationSheet), findsOneWidget);
          expect(find.byType(MilestoneCelebrationSheet), findsNothing);
          repository.completed = true;
          await tester.pump(const Duration(milliseconds: 750));
          await tester.pumpAndSettle();
        } else {
          await tester.pumpAndSettle();
          expect(find.text('Home'), findsOneWidget);
          if (!confirmedBeforeReturn) {
            expect(find.byType(StreakCelebrationSheet), findsNothing);
            repository.completed = true;
            await tester.pump(const Duration(seconds: 10));
            await tester.pumpAndSettle();
          }
        }
        expect(find.byType(StreakCelebrationSheet), findsOneWidget);
        expect(find.text('Streak secured!'), findsOneWidget);
        expect(find.text('Milestone unlocked!'), findsOneWidget);
        expect(find.text('+50'), findsOneWidget);
        await tester.ensureVisible(find.text('OK'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        controller.requestHomeCelebration(_quizId);
        await controller.refresh();
        await tester.pumpAndSettle();
        expect(find.byType(StreakCelebrationSheet), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'real Home screen returns to its top and reveals the confirmed streak',
    (tester) async {
      final repository = _StreakRepository();
      final controller = StreakController(
        userId: _student.id,
        repository: repository,
        refreshCoins: () async {},
        invalidateCalendar: () {},
      );
      final router = GoRouter(
        initialLocation: '/home',
        observers: [routeObserver],
        routes: [
          GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
          GoRoute(
            path: '/results',
            builder: (_, _) => const QuizResultsScreen(quizId: _quizId),
          ),
        ],
      );
      addTearDown(router.dispose);

      final finished = _finished(
        runtime: RuntimeState(
          phase: QuizPhase.results,
          remainingTimeMs: 5000,
          phaseStartedAt: null,
          phaseEndsAt: null,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _SignedIn(_student)),
            quizRuntimeControllerProvider(_quizId)
                .overrideWith((ref) => _FinishedQuiz(finished)),
            streakProvider.overrideWith((ref) => controller),
            streakCalendarProvider.overrideWith(
              (ref, month) => repository.getCalendar(month),
            ),
            myQuizzesProvider.overrideWith(
              (ref) async => List.generate(
                5,
                (i) => MyQuizSummary(
                  id: 'upcoming-$i',
                  title: 'Practice quiz',
                  coverImageUrl: null,
                  scheduledStartTime: DateTime.now().add(
                    const Duration(hours: 1),
                  ),
                  status: 'SCHEDULED',
                  visibility: 'PUBLIC',
                  streakEnabled: true,
                  questionCount: 5,
                ),
              ),
            ),
            latestHistoryResultProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final homeScroll = find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(homeScroll, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(homeScroll).position.pixels,
        greaterThan(0),
      );

      router.push<void>('/results');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      repository.completed = true;
      await controller.refresh();
      await tester.pump();
      expect(find.byType(StreakCelebrationSheet), findsNothing);
      await tester.tap(find.text('Back to Home'));
      await tester.pumpAndSettle();
      expect(find.byType(StreakCelebrationSheet), findsOneWidget);

      await tester.ensureVisible(find.text('OK'));
      await tester.tap(find.text('OK'));
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(StreakCelebrationSheet), findsNothing);
      expect(tester.state<ScrollableState>(homeScroll).position.pixels, 0);
      expect(find.text('10 day streak'), findsOneWidget);
      expect(
        find.bySemanticsLabel('2026-12-23, participated, today'),
        findsOneWidget,
      );
      expect(find.text('40 days to 50-day goal'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  const phones = {
    'iPhone SE': (size: Size(375, 667), top: 20.0, bottom: 0.0),
    'iPhone 17 Pro': (size: Size(402, 874), top: 62.0, bottom: 34.0),
  };

  for (final MapEntry(key: name, value: phone) in phones.entries) {
    testWidgets('results screen fits without overflow on $name', (
      tester,
    ) async {
      final overflows = await _showResults(
        tester,
        size: phone.size,
        top: phone.top,
        bottom: phone.bottom,
        state: _finished(),
      );

      expect(overflows, isEmpty);
      expect(find.text('1 player competed'), findsOneWidget);
      expect(find.text('You earned'), findsOneWidget);
      expect(find.text('+42 BI Coins'), findsOneWidget);
      expect(find.text('1,250'), findsOneWidget);
    });
  }

  testWidgets('no coins card when the student earned no coins', (tester) async {
    final overflows = await _showResults(
      tester,
      size: const Size(402, 874),
      top: 62,
      bottom: 34,
      state: _finished(coins: 0, balance: null),
    );

    expect(overflows, isEmpty);
    expect(find.text('You earned'), findsNothing);
  });
}
