import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/quiz_models.dart';
import '../providers/quiz_providers.dart';
import 'quiz_coin_reward.dart';
import '../../auth/providers/auth_provider.dart';
import '../../coins/providers/coin_balance_provider.dart';
import '../../../core/navigation/app_tab.dart';
import '../../streak/providers/streak_provider.dart';
import '../../../config/app_config.dart';
import '../../../shared/widgets/shared_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class QuizResultsScreen extends ConsumerStatefulWidget {
  final String quizId;
  const QuizResultsScreen({super.key, required this.quizId});

  @override
  ConsumerState<QuizResultsScreen> createState() => _QuizResultsScreenState();
}

class _QuizResultsScreenState extends ConsumerState<QuizResultsScreen>
    with TickerProviderStateMixin {
  late AnimationController _headerCtrl;
  late AnimationController _thirdCtrl;
  late AnimationController _secondCtrl;
  late AnimationController _firstCtrl;
  late AnimationController _firstGlowCtrl;
  late final Ticker _confettiTicker;
  final ValueNotifier<double> _confettiProgress = ValueNotifier<double>(0);
  bool _confettiActive = false;
  late AnimationController _bottomCtrl;
  late AnimationController _cardCtrl;

  late Animation<double> _headerFade;
  late Animation<Offset> _headerSlide;

  late Animation<double> _thirdRise;
  late Animation<double> _secondRise;
  late Animation<double> _firstScale;
  late Animation<double> _firstFade;

  late Animation<double> _bottomSlide;
  late Animation<double> _bottomFade;

  late Animation<double> _cardScale;
  late Animation<double> _cardFade;

  final List<_Particle> _particles = [];

  bool _sequenceStarted = false;
  bool _homeReturnRequested = false;

  /// Set once the "Your result" card has popped in. The BI Coins card waits
  /// for this so the two don't animate on top of each other.
  bool _coinStageReached = false;

  /// Kept from initState so dispose() can leave the quiz: Riverpod doesn't
  /// allow `ref` once the widget is unmounted, which happens before
  /// dispose() runs.
  late final QuizRuntimeController _runtime;
  late final StreakController? _streakController;

  @override
  void initState() {
    super.initState();
    _runtime = ref.read(quizRuntimeControllerProvider(widget.quizId).notifier);
    _streakController = _runtime.streakEnabled != false
        ? ref.read(streakProvider.notifier)
        : null;

    // Register the visit as soon as results are entered, regardless of
    // how the route eventually closes (button, gesture or replacement).
    final streakController = _streakController;
    final quizId = widget.quizId;
    final quizState = ref.read(quizRuntimeControllerProvider(quizId));
    final phaseEndsAt = quizState.runtime?.phaseEndsAt;
    final initialDelay =
        quizState.phase == QuizPhase.results && phaseEndsAt != null
        ? phaseEndsAt.difference(quizState.estimatedServerNow())
        : Duration.zero;
    Future.microtask(() {
      if (streakController?.mounted == true) {
        streakController!.checkQuizCompletion(
          quizId,
          initialDelay: initialDelay,
        );
      }
    });

    for (int i = 0; i < 110; i++) {
      _particles.add(_Particle.random(i));
    }

    _headerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _headerFade = CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut);
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOutCubic));

    _thirdCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _thirdRise = CurvedAnimation(parent: _thirdCtrl, curve: Curves.elasticOut);

    _secondCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _secondRise = CurvedAnimation(
      parent: _secondCtrl,
      curve: Curves.elasticOut,
    );

    _firstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _firstScale = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _firstCtrl, curve: Curves.elasticOut));
    _firstFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _firstCtrl,
        curve: const Interval(0.0, 0.35, curve: Curves.easeIn),
      ),
    );

    _firstGlowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _confettiTicker = createTicker((elapsed) {
      _confettiProgress.value = elapsed.inMilliseconds / 1000.0;
    });

    _bottomCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bottomSlide = Tween<double>(
      begin: 60,
      end: 0,
    ).animate(CurvedAnimation(parent: _bottomCtrl, curve: Curves.easeOutCubic));
    _bottomFade = CurvedAnimation(parent: _bottomCtrl, curve: Curves.easeOut);

    _cardCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _cardScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.8,
          end: 1.05,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.05,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 40,
      ),
    ]).animate(_cardCtrl);
    _cardFade = CurvedAnimation(
      parent: _cardCtrl,
      curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
    );
  }

  void _checkStreak(QuizPhase phase) {
    final controller = _streakController;
    if (controller?.mounted == true &&
        (phase == QuizPhase.results || phase == QuizPhase.completed)) {
      controller!.checkQuizCompletion(
        widget.quizId,
        expedite: phase == QuizPhase.completed,
      );
    }
  }

  Future<void> _runSequence() async {
    if (!mounted) return;
    _headerCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 400));

    if (!mounted) return;
    _thirdCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 850));

    if (!mounted) return;
    _secondCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 850));

    if (!mounted) return;
    _firstCtrl.forward();
    setState(() => _confettiActive = true);
    _confettiTicker.start();
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 700));

    if (!mounted) return;

    _bottomCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 200));

    if (!mounted) return;
    _cardCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 350));

    if (!mounted) return;
    setState(() => _coinStageReached = true);
  }

  @override
  void dispose() {
    // Leave the quiz once this screen is fully gone. Doing it right here
    // would reset the runtime state while this widget is still subscribed
    // to it, which tries to rebuild a widget that's being removed.
    final runtime = _runtime;
    final streakController = _streakController;
    final quizId = widget.quizId;
    final showConfirmation =
        runtime.streakEnabled == true && runtime.hasAcceptedAnswer;
    final alreadyRequested = _homeReturnRequested;
    Future.microtask(() {
      if (!alreadyRequested && streakController?.mounted == true) {
        streakController!.requestHomeCelebration(
          quizId,
          expedite: true,
          showConfirmation: showConfirmation,
        );
      }
      if (runtime.mounted) runtime.leaveQuiz();
    });
    _headerCtrl.dispose();
    _thirdCtrl.dispose();
    _secondCtrl.dispose();
    _firstCtrl.dispose();
    _firstGlowCtrl.dispose();
    _confettiTicker.dispose();
    _confettiProgress.dispose();
    _bottomCtrl.dispose();
    _cardCtrl.dispose();
    super.dispose();
  }

  LeaderboardEntry _placeholder(int rank) => LeaderboardEntry(
    rank: rank,
    userId: '',
    fullName: '—',
    profileImage: null,
    totalScore: 0,
  );

  // Force the Home tab's quiz list / recent activity to refetch immediately
  // (rather than waiting for its 10s poll) so this just-completed quiz
  // doesn't linger in "Upcoming Quizzes" for even a moment after we land back.
  // The coin balance is refreshed too, since this quiz may have awarded coins.
  void _backToHome(BuildContext context) {
    ref.invalidate(myQuizzesProvider);
    ref.invalidate(latestHistoryResultProvider);
    ref.read(coinBalanceControllerProvider).refresh(force: true);
    _prepareHomeReturn();
    context.go('/home');
  }

  void _prepareHomeReturn({bool defer = false}) {
    if (_homeReturnRequested) return;
    _homeReturnRequested = true;

    final controller = _streakController;
    final tab = ref.read(selectedTabProvider.notifier);
    final quizId = widget.quizId;
    final showConfirmation =
        _runtime.streakEnabled == true && _runtime.hasAcceptedAnswer;

    void registerReturn() {
      if (controller?.mounted == true) {
        controller!.requestHomeCelebration(
          quizId,
          expedite: true,
          showConfirmation: showConfirmation,
        );
      }
      if (tab.mounted) tab.state = AppTab.home;
    }

    // A native pop can run during Navigator's page reconciliation. Capture
    // the providers now and update them after that frame's build completes.
    if (defer) {
      Future.microtask(registerReturn);
    } else {
      registerReturn();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && mounted) _prepareHomeReturn(defer: true);
      },
      child: _buildResults(context),
    );
  }

  Widget _buildResults(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quizState = ref.watch(quizRuntimeControllerProvider(widget.quizId));
    ref.listen<QuizPhase>(
      quizRuntimeControllerProvider(widget.quizId)
          .select((state) => state.phase),
      (_, next) => _checkStreak(next),
    );
    final myId = ref.watch(authProvider).user?.id;
    final myName = ref.watch(authProvider).user?.fullName ?? 'You';

    if (quizState.connectionStatus != SocketConnectionStatus.connected &&
        quizState.leaderboard.isEmpty &&
        quizState.myFinalResult == null) {
      return Scaffold(
        backgroundColor: AppConfig.scaffoldColor(isDark),
        body: const Center(
          child: CircularProgressIndicator(color: AppConfig.primaryColor),
        ),
      );
    }

    final leaderboard = List<LeaderboardEntry>.from(quizState.leaderboard)
      ..sort((a, b) => a.rank.compareTo(b.rank));

    if (!_sequenceStarted &&
        (leaderboard.isNotEmpty || quizState.myFinalResult != null)) {
      _sequenceStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _runSequence());
    }

    final top1 = leaderboard.isNotEmpty ? leaderboard[0] : _placeholder(1);
    final top2 = leaderboard.length > 1 ? leaderboard[1] : _placeholder(2);
    final top3 = leaderboard.length > 2 ? leaderboard[2] : _placeholder(3);

    // Prefer the entry from the leaderboard (covers the case where the
    // student is inside the top-10); fall back to a synthetic entry built
    // from the targeted `finalResults` event (covers being outside top-10).
    LeaderboardEntry yourEntry;
    LeaderboardEntry? inList;
    if (myId != null) {
      for (final e in leaderboard) {
        if (e.userId == myId) {
          inList = e;
          break;
        }
      }
    }
    if (inList != null) {
      yourEntry = inList;
    } else if (quizState.myFinalResult != null) {
      yourEntry = LeaderboardEntry(
        rank: quizState.myFinalResult!.rank ?? leaderboard.length + 1,
        userId: myId ?? '',
        fullName: myName,
        profileImage: null,
        totalScore: quizState.myFinalResult!.totalScore,
      );
    } else {
      yourEntry = _placeholder(leaderboard.length + 1);
    }

    // Exact participant count, as reported by the backend (leaderboard
    // size), independent of the top-10-only leaderboard slice above.
    final totalParticipants = quizState.totalParticipants;

    // Coins come with the targeted `finalResults` event. Nothing is shown
    // when the quiz doesn't reward coins or the student earned none.
    final myResult = quizState.myFinalResult;
    final showCoins = _coinStageReached && (myResult?.hasCoins ?? false);

    return Scaffold(
      backgroundColor: AppConfig.scaffoldColor(isDark),
      body: Stack(
        children: [
          if (_confettiActive)
            ValueListenableBuilder<double>(
              valueListenable: _confettiProgress,
              builder: (_, progress, __) => CustomPaint(
                painter: _ConfettiPainter(
                  progress: progress,
                  particles: _particles,
                ),
                size: MediaQuery.of(context).size,
              ),
            ),

          AnimatedBuilder(
            animation: Listenable.merge([_firstFade, _firstGlowCtrl]),
            builder: (_, __) {
              final base = _firstFade.value;
              final pulse = _firstGlowCtrl.value;
              return Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: MediaQuery.of(context).size.height * 0.55,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.topCenter,
                      radius: 0.85,
                      colors: [
                        AppConfig.rankGold.withOpacity(
                          (0.07 + pulse * 0.07) * base,
                        ),
                        AppConfig.transparentColor,
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          SafeArea(
            child: Column(
              children: [
                const AppBrandBar(
                  logoSize: 15,
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                ),

                FadeTransition(
                  opacity: _headerFade,
                  child: SlideTransition(
                    position: _headerSlide,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Column(
                        children: [
                          Text(
                            '🏆  Quiz Complete!',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: AppConfig.bodyTextColor(isDark),
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$totalParticipants '
                            '${totalParticipants == 1 ? 'player' : 'players'} '
                            'competed',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppConfig.mutedTextColor(isDark),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Expanded(
                  flex: 5,
                  child: ClipRect(
                    // The podium has a fixed natural height (~275pt for the
                    // winner's column). On phones where this area is shorter,
                    // shrink it to fit instead of overflowing; it never grows.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomCenter,
                      child: _AnimatedPodium(
                        top1: top1,
                        top2: top2,
                        top3: top3,
                        thirdRise: _thirdRise,
                        secondRise: _secondRise,
                        firstScale: _firstScale,
                        firstFade: _firstFade,
                        firstGlowCtrl: _firstGlowCtrl,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),

                Expanded(
                  flex: 6,
                  child: AnimatedBuilder(
                    animation: _bottomCtrl,
                    builder: (_, child) => Opacity(
                      opacity: _bottomFade.value,
                      child: Transform.translate(
                        offset: Offset(0, _bottomSlide.value),
                        child: child,
                      ),
                    ),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Column(
                        children: [
                          AnimatedBuilder(
                            animation: _cardCtrl,
                            builder: (_, child) => Opacity(
                              opacity: _cardFade.value,
                              child: Transform.scale(
                                scale: _cardScale.value,
                                child: child,
                              ),
                            ),
                            child: _YourResultCard(
                              entry: yourEntry,
                              totalParticipants: totalParticipants,
                              isDark: isDark,
                            ),
                          ),
                          // BI Coins earned. Grows in smoothly, so the
                          // leaderboard below eases down instead of jumping,
                          // even when the coins arrive after the podium.
                          AnimatedSize(
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: showCoins
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: QuizCoinReward(result: myResult!),
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          const SizedBox(height: 20),
                          _FullLeaderboardSection(
                            entries: leaderboard,
                            yourEntry: yourEntry,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),

                AnimatedBuilder(
                  animation: _bottomFade,
                  builder: (_, child) =>
                      Opacity(opacity: _bottomFade.value, child: child),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _backToHome(context),
                        icon: const Icon(Icons.home_rounded, size: 20),
                        label: const Text(
                          'Back to Home',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppConfig.primaryColor,
                          foregroundColor: AppConfig.bodyTextLight,
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedPodium extends StatelessWidget {
  final LeaderboardEntry top1, top2, top3;
  final Animation<double> thirdRise;
  final Animation<double> secondRise;
  final Animation<double> firstScale;
  final Animation<double> firstFade;
  final AnimationController firstGlowCtrl;
  final bool isDark;

  const _AnimatedPodium({
    required this.top1,
    required this.top2,
    required this.top3,
    required this.thirdRise,
    required this.secondRise,
    required this.firstScale,
    required this.firstFade,
    required this.firstGlowCtrl,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedBuilder(
          animation: secondRise,
          builder: (_, child) => FractionalTranslation(
            translation: Offset(0, 1.0 - secondRise.value.clamp(0.0, 1.0)),
            child: Opacity(
              opacity: secondRise.value.clamp(0.0, 1.0),
              child: child,
            ),
          ),
          child: _PodiumColumn(
            entry: top2,
            podiumHeight: 90,
            avatarSize: 52,
            medal: '🥈',
            color: AppConfig.rankSilver,
            rank: 2,
            isWinner: false,
            glowCtrl: null,
            isDark: isDark,
          ),
        ),

        const SizedBox(width: 6),

        AnimatedBuilder(
          animation: Listenable.merge([firstScale, firstFade]),
          builder: (_, child) => Transform.scale(
            scale: firstScale.value.clamp(0.0, 1.1),
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: firstFade.value.clamp(0.0, 1.0),
              child: child,
            ),
          ),
          child: _PodiumColumn(
            entry: top1,
            podiumHeight: 120,
            avatarSize: 66,
            medal: '👑',
            color: AppConfig.rankGold,
            rank: 1,
            isWinner: true,
            glowCtrl: firstGlowCtrl,
            isDark: isDark,
          ),
        ),

        const SizedBox(width: 6),

        AnimatedBuilder(
          animation: thirdRise,
          builder: (_, child) => FractionalTranslation(
            translation: Offset(0, 1.0 - thirdRise.value.clamp(0.0, 1.0)),
            child: Opacity(
              opacity: thirdRise.value.clamp(0.0, 1.0),
              child: child,
            ),
          ),
          child: _PodiumColumn(
            entry: top3,
            podiumHeight: 70,
            avatarSize: 48,
            medal: '🥉',
            color: AppConfig.rankBronze,
            rank: 3,
            isWinner: false,
            glowCtrl: null,
            isDark: isDark,
          ),
        ),
      ],
    );
  }
}

class _PodiumColumn extends StatelessWidget {
  final LeaderboardEntry entry;
  final double podiumHeight;
  final double avatarSize;
  final String medal;
  final Color color;
  final int rank;
  final bool isWinner;
  final AnimationController? glowCtrl;
  final bool isDark;

  const _PodiumColumn({
    required this.entry,
    required this.podiumHeight,
    required this.avatarSize,
    required this.medal,
    required this.color,
    required this.rank,
    required this.isWinner,
    required this.glowCtrl,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final double colWidth = isWinner ? 102.0 : 88.0;
    final fgColor = AppConfig.accentOnSurface(isDark, color);
    final initial = entry.fullName.isNotEmpty
        ? entry.fullName[0].toUpperCase()
        : '?';

    Widget avatar = Container(
      width: avatarSize,
      height: avatarSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: isDark ? 0.15 : 0.22),
        border: Border.all(
          color: fgColor.withValues(
            alpha: isDark ? (isWinner ? 0.75 : 0.45) : (isWinner ? 0.65 : 0.50),
          ),
          width: isWinner ? 2.5 : 2.0,
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: isWinner ? 26 : 20,
            fontWeight: FontWeight.w900,
            color: fgColor,
          ),
        ),
      ),
    );

    if (isWinner && glowCtrl != null) {
      avatar = AnimatedBuilder(
        animation: glowCtrl!,
        builder: (_, child) => Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(
                  alpha: (isDark ? 0.15 : 0.25) + glowCtrl!.value * 0.30,
                ),
                blurRadius: 18 + glowCtrl!.value * 18,
                spreadRadius: glowCtrl!.value * 5,
              ),
            ],
          ),
          child: child,
        ),
        child: avatar,
      );
    }

    return SizedBox(
      width: colWidth,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(medal, style: TextStyle(fontSize: isWinner ? 30 : 22)),
          const SizedBox(height: 5),
          avatar,
          const SizedBox(height: 6),
          Text(
            entry.fullName,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isWinner ? 13 : 11,
              fontWeight: FontWeight.w800,
              color: fgColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${entry.totalScore} pts',
            style: TextStyle(
              fontSize: isWinner ? 12 : 10,
              fontWeight: FontWeight.w600,
              color: fgColor.withValues(alpha: isDark ? 0.75 : 0.92),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: colWidth,
            height: podiumHeight,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(
                    alpha: isDark ? (isWinner ? 0.22 : 0.12) : (isWinner ? 0.28 : 0.20),
                  ),
                  color.withValues(alpha: isDark ? 0.05 : 0.08),
                ],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              border: Border.all(
                color: fgColor.withValues(
                  alpha: isDark ? (isWinner ? 0.38 : 0.20) : (isWinner ? 0.40 : 0.28),
                ),
                width: isWinner ? 1.5 : 1.0,
              ),
            ),
            child: Center(
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: isWinner ? 44 : 32,
                  fontWeight: FontWeight.w900,
                  color: fgColor.withValues(alpha: isDark ? 0.16 : 0.26),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _YourResultCard extends StatelessWidget {
  final LeaderboardEntry entry;
  final int totalParticipants;
  final bool isDark;
  const _YourResultCard({
    required this.entry,
    required this.totalParticipants,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final rankColor = entry.rank == 1
        ? AppConfig.rankGold
        : entry.rank == 2
        ? AppConfig.rankSilver
        : entry.rank == 3
        ? AppConfig.rankBronze
        : AppConfig.quizAnswerColors[0];
    // Backgrounds/tints keep the raw palette color; text/icon foregrounds
    // use the theme-aware, legible variant.
    final rankTextColor = AppConfig.accentOnSurface(isDark, rankColor);

    final String tagline = entry.rank == 1
        ? '🎉 You won! Incredible!'
        : entry.rank == 2
        ? '🎊 Runner-up — amazing!'
        : entry.rank == 3
        ? '⭐ Top 3 — well played!'
        : '💪 Keep pushing!';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            rankColor.withOpacity(isDark ? 0.16 : 0.25),
            AppConfig.cardColor(isDark),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: rankColor.withOpacity(isDark ? 0.30 : 0.45)),
        boxShadow: [
          BoxShadow(
            color: rankColor.withOpacity(isDark ? 0.08 : 0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'YOUR RESULT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: rankTextColor.withOpacity(0.8),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: rankColor.withOpacity(isDark ? 0.12 : 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? rankTextColor
                          : rankTextColor.withOpacity(0.9),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _ResultStat(
                value: '#${entry.rank}',
                label: 'Final Rank',
                color: rankTextColor,
                big: true,
                isDark: isDark,
              ),
              _divider(isDark),
              _ResultStat(
                value: '${entry.totalScore}',
                label: 'Total Score',
                color: AppConfig.accentOnSurface(
                  isDark,
                  AppConfig.primaryColor,
                ),
                big: false,
                isDark: isDark,
              ),
              _divider(isDark),
              _ResultStat(
                value: '$totalParticipants',
                label: 'Players',
                color: AppConfig.mutedTextColor(isDark),
                big: false,
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _divider(bool isDark) =>
      Container(width: 1, height: 48, color: AppConfig.subtleOverlay(isDark));
}

class _ResultStat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final bool big;
  final bool isDark;

  const _ResultStat({
    required this.value,
    required this.label,
    required this.color,
    required this.big,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: big ? 36 : 22,
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: AppConfig.mutedTextColor(isDark),
          ),
        ),
      ],
    );
  }
}

class _FullLeaderboardSection extends StatefulWidget {
  final List<LeaderboardEntry> entries;
  final LeaderboardEntry yourEntry;
  final bool isDark;
  const _FullLeaderboardSection({
    required this.entries,
    required this.yourEntry,
    required this.isDark,
  });

  @override
  State<_FullLeaderboardSection> createState() =>
      _FullLeaderboardSectionState();
}

class _FullLeaderboardSectionState extends State<_FullLeaderboardSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final entries = _expanded
        ? widget.entries
        : widget.entries.take(5).toList();

    final isYourEntryVisible = entries.any(
      (e) => e.userId.isNotEmpty && e.userId == widget.yourEntry.userId,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'LEADERBOARD',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: AppConfig.mutedTextColor(widget.isDark),
              ),
            ),
            const Spacer(),
            if (widget.entries.length > 5)
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Row(
                  children: [
                    Text(
                      _expanded ? 'Show less' : 'Show all',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppConfig.accentOnSurface(
                          widget.isDark,
                          AppConfig.primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppConfig.accentOnSurface(
                        widget.isDark,
                        AppConfig.primaryColor,
                      ),
                      size: 18,
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ...entries.map((entry) {
          final isYou =
              entry.userId.isNotEmpty &&
              entry.userId == widget.yourEntry.userId;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _LeaderRow(
              entry: entry,
              isYou: isYou,
              isDark: widget.isDark,
            ),
          );
        }),
        if (!isYourEntryVisible) ...[
          const SizedBox(height: 4),
          _YourRankDivider(entry: widget.yourEntry, isDark: widget.isDark),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class _LeaderRow extends StatelessWidget {
  final LeaderboardEntry entry;
  final bool isYou;
  final bool isDark;

  const _LeaderRow({
    required this.entry,
    required this.isYou,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final medal = entry.rank == 1
        ? '🥇'
        : entry.rank == 2
        ? '🥈'
        : entry.rank == 3
        ? '🥉'
        : null;

    final rowColor = isYou
        ? AppConfig.rankGold
        : entry.rank <= 3 && entry.rank >= 1
        ? [
            AppConfig.rankGold,
            AppConfig.rankSilver,
            AppConfig.rankBronze,
          ][entry.rank - 1]
        : AppConfig.mutedTextColor(isDark);
    final rowFgColor = AppConfig.accentOnSurface(isDark, rowColor);
    final youFgColor = AppConfig.accentOnSurface(isDark, AppConfig.rankGold);

    final initial = entry.fullName.isNotEmpty
        ? entry.fullName[0].toUpperCase()
        : '?';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isYou
            ? AppConfig.rankGold.withValues(alpha: isDark ? 0.07 : 0.14)
            : entry.rank <= 3 && entry.rank >= 1
            ? rowColor.withValues(alpha: isDark ? 0.05 : 0.12)
            : AppConfig.cardColor(isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isYou
              ? youFgColor.withValues(alpha: isDark ? 0.25 : 0.42)
              : entry.rank <= 3 && entry.rank >= 1
              ? rowFgColor.withValues(alpha: isDark ? 0.15 : 0.26)
              : AppConfig.subtleOverlay(isDark),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: medal != null
                ? Text(
                    medal,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  )
                : Text(
                    '${entry.rank}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isYou
                          ? youFgColor
                          : AppConfig.mutedTextColor(isDark),
                    ),
                  ),
          ),
          const SizedBox(width: 4),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rowColor.withValues(alpha: isYou ? 0.18 : 0.12),
              border: Border.all(
                color: rowFgColor.withValues(
                  alpha: isDark ? (isYou ? 0.4 : 0.2) : (isYou ? 0.5 : 0.35),
                ),
              ),
            ),
            child: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: rowFgColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isYou ? '${entry.fullName} (You)' : entry.fullName,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isYou ? FontWeight.w800 : FontWeight.w500,
                color: isYou
                    ? youFgColor
                    : AppConfig.bodyTextColor(isDark),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${entry.totalScore}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: isYou
                      ? youFgColor
                      : AppConfig.bodyTextColor(isDark),
                ),
              ),
              Text(
                'pts',
                style: TextStyle(
                  fontSize: 10,
                  color: AppConfig.mutedTextColor(isDark),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YourRankDivider extends StatelessWidget {
  final LeaderboardEntry entry;
  final bool isDark;
  const _YourRankDivider({required this.entry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: AppConfig.subtleOverlay(isDark))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '· · ·',
                style: TextStyle(
                  fontSize: 14,
                  color: AppConfig.mutedTextColor(isDark).withOpacity(0.5),
                  letterSpacing: 4,
                ),
              ),
            ),
            Expanded(child: Divider(color: AppConfig.subtleOverlay(isDark))),
          ],
        ),
        const SizedBox(height: 8),
        _LeaderRow(entry: entry, isYou: true, isDark: isDark),
      ],
    );
  }
}

class _Particle {
  final double x;
  final double speed;
  final double size;
  final Color color;
  final double swayAmount;
  final double swayFreq;
  final double swayPhase;
  final double phase;
  final double rotation;
  final double spin;
  final double fadeStart;
  final bool isCircle;

  _Particle({
    required this.x,
    required this.speed,
    required this.size,
    required this.color,
    required this.swayAmount,
    required this.swayFreq,
    required this.swayPhase,
    required this.phase,
    required this.rotation,
    required this.spin,
    required this.fadeStart,
    required this.isCircle,
  });

  factory _Particle.random(int seed) {
    final colors = AppConfig.quizConfettiColors;
    final rnd = math.Random(seed * 7919 + 104729);
    return _Particle(
      x: rnd.nextDouble(),
      speed: 0.035 + rnd.nextDouble() * 0.28,
      size: 3.5 + rnd.nextDouble() * 8.5,
      color: colors[rnd.nextInt(colors.length)],
      swayAmount: 0.01 + rnd.nextDouble() * 0.06,
      swayFreq: 0.6 + rnd.nextDouble() * 3.2,
      swayPhase: rnd.nextDouble() * math.pi * 2,
      phase: rnd.nextDouble(),
      rotation: rnd.nextDouble() * math.pi * 2,
      spin: (rnd.nextBool() ? 1 : -1) * (0.4 + rnd.nextDouble() * 3.0),
      fadeStart: 0.68 + rnd.nextDouble() * 0.22,
      isCircle: rnd.nextDouble() < 0.25,
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final List<_Particle> particles;

  _ConfettiPainter({required this.progress, required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final t = (progress * p.speed + p.phase) % 1.0;
      final x =
          (p.x +
              p.swayAmount *
                  math.sin(t * math.pi * 2 * p.swayFreq + p.swayPhase)) *
          size.width;
      final y = -20 + t * (size.height + 30);
      final opacity = t < 0.08
          ? t / 0.08
          : t > p.fadeStart
          ? (1 - (t - p.fadeStart) / (1.0 - p.fadeStart)).clamp(0.0, 1.0)
          : 1.0;

      final paint = Paint()
        ..color = p.color.withOpacity((opacity * 0.92).clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + t * math.pi * 2 * p.spin);

      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.size * 0.5, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size,
              height: p.size * 0.42,
            ),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}
