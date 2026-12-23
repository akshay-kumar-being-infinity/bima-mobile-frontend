import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Keeps a pending results visit and the last acknowledged credit across an
/// app restart. The key is scoped to the authenticated student's database ID.
class StreakCelebrationStore {
  final String userId;

  const StreakCelebrationStore(this.userId);

  String get _key => 'streak_celebration_$userId';

  Future<({Set<String> pending, String? consumed, String? milestone})>
  load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) {
      return (pending: <String>{}, consumed: null, milestone: null);
    }

    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (
      pending: (json['pending'] as List? ?? []).cast<String>().toSet(),
      consumed: json['consumed'] as String?,
      milestone: json['milestone'] as String?,
    );
  }

  Future<void> save(
    Set<String> pending,
    String? consumed, {
    String? milestone,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final recent = pending.toList(growable: false);
    await prefs.setString(
      _key,
      jsonEncode({
        // A results visit can only correspond to one day's credit. Retain
        // a bounded history for delayed processing and restored sessions.
        'pending': recent.length > 50
            ? recent.sublist(recent.length - 50)
            : recent,
        'consumed': consumed,
        'milestone': milestone,
      }),
    );
  }
}
