/// Calendar dates are supplied by the backend in IST. Represent them as
/// UTC-midnight dates to keep calendar arithmetic independent of device zones.
DateTime parseStreakDay(String value) => DateTime.parse('${value}T00:00:00Z');

String streakDayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

class StreakCredit {
  final String? sourceQuizId;
  final DateTime creditedAt;

  const StreakCredit({required this.sourceQuizId, required this.creditedAt});

  /// The backend gives each real daily credit a source and timestamp.
  /// Repeated responses for the same credit share this identity.
  String get key => '$sourceQuizId:${creditedAt.toUtc().toIso8601String()}';

  factory StreakCredit.fromJson(Map<String, dynamic> json) => StreakCredit(
    sourceQuizId: json['sourceQuizId'] as String?,
    creditedAt: DateTime.parse(json['creditedAt'] as String),
  );
}

class AchievedMilestone {
  final int days;
  final int coinsAwarded;
  final DateTime achievedAt;

  const AchievedMilestone({
    required this.days,
    required this.coinsAwarded,
    required this.achievedAt,
  });

  factory AchievedMilestone.fromJson(Map<String, dynamic> json) =>
      AchievedMilestone(
        days: json['days'] as int,
        coinsAwarded: json['coinsAwarded'] as int,
        achievedAt: DateTime.parse(json['achievedAt'] as String),
      );
}

class NextMilestone {
  final int days;
  final int coinReward;
  final int progressDays;
  final int remainingDays;

  const NextMilestone({
    required this.days,
    required this.coinReward,
    required this.progressDays,
    required this.remainingDays,
  });

  factory NextMilestone.fromJson(Map<String, dynamic> json) => NextMilestone(
    days: json['days'] as int,
    coinReward: json['coinReward'] as int,
    progressDays: json['progressDays'] as int,
    remainingDays: json['remainingDays'] as int,
  );
}

class StreakSummary {
  final int currentStreak;
  final int longestStreak;
  final bool completedToday;
  final DateTime? lastParticipationDate;
  final DateTime today;
  final StreakCredit? todayCredit;
  final List<AchievedMilestone> achievedMilestones;
  final NextMilestone? nextMilestone;

  const StreakSummary({
    required this.currentStreak,
    required this.longestStreak,
    required this.completedToday,
    required this.lastParticipationDate,
    required this.today,
    required this.todayCredit,
    required this.achievedMilestones,
    required this.nextMilestone,
  });

  factory StreakSummary.fromJson(Map<String, dynamic> json) => StreakSummary(
    currentStreak: json['currentStreak'] as int,
    longestStreak: json['longestStreak'] as int,
    completedToday: json['completedToday'] as bool,
    lastParticipationDate: json['lastParticipationDate'] == null
        ? null
        : parseStreakDay(json['lastParticipationDate'] as String),
    today: parseStreakDay(json['today'] as String),
    todayCredit: json['todayCredit'] == null
        ? null
        : StreakCredit.fromJson(json['todayCredit'] as Map<String, dynamic>),
    achievedMilestones: (json['achievedMilestones'] as List)
        .map((item) => AchievedMilestone.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
    nextMilestone: json['nextMilestone'] == null
        ? null
        : NextMilestone.fromJson(json['nextMilestone'] as Map<String, dynamic>),
  );

  bool creditedBy(String quizId) =>
      completedToday && todayCredit?.sourceQuizId == quizId;

  /// Daily credit is inserted before its rewards in a single backend
  /// transaction with a 15-second timeout. Their recorded timestamps can
  /// differ by the time between those two writes. Earlier ledger rewards
  /// remain historical achievements rather than a newly earned reward.
  List<AchievedMilestone> milestonesEarnedIn(String quizId) {
    if (!creditedBy(quizId)) return const [];
    final creditTime = todayCredit!.creditedAt;
    return achievedMilestones
        .where((reward) {
          final elapsed = reward.achievedAt.difference(creditTime);
          return !elapsed.isNegative && elapsed <= const Duration(seconds: 15);
        })
        .toList(growable: false);
  }

  String get dailyMessage {
    if (completedToday) return 'Today’s streak is secured!';
    if (currentStreak > 0) return 'Play a streak quiz today to keep it going.';
    if (longestStreak > 0) return 'Start a new streak with your next quiz.';
    return 'Play a streak quiz to start your first streak.';
  }
}

class StreakCalendar {
  final String month;
  final DateTime today;
  final Set<DateTime> days;

  const StreakCalendar({
    required this.month,
    required this.today,
    required this.days,
  });

  factory StreakCalendar.fromJson(Map<String, dynamic> json) => StreakCalendar(
    month: json['month'] as String,
    today: parseStreakDay(json['today'] as String),
    days: (json['days'] as List)
        .map((value) => parseStreakDay(value as String))
        .toSet(),
  );
}
