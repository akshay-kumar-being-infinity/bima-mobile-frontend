import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/network/api_client.dart';
import 'streak_models.dart';

class StreakRepository {
  Future<Options> _authOptions() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Sign in to view your streak.');
    return Options(
      headers: {'Authorization': 'Bearer $token'},
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    );
  }

  Future<StreakSummary> getSummary() async {
    final response = await ApiClient.dio.get(
      '/streak/me',
      options: await _authOptions(),
    );
    return StreakSummary.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<StreakCalendar> getCalendar(String month) async {
    final response = await ApiClient.dio.get(
      '/streak/me/calendar',
      queryParameters: {'month': month},
      options: await _authOptions(),
    );
    return StreakCalendar.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }
}
