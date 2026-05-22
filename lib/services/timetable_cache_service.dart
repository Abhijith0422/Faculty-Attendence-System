import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Caches today's timetable on the device so that notifications can be
/// scheduled even without a network connection.
///
/// Storage keys:
///   timetable_cache_date   → "yyyy-MM-dd" of the last cached day
///   timetable_cache_data   → JSON-encoded List<Map<String,dynamic>> of classes
class TimetableCacheService {
  static const _keyDate = 'timetable_cache_date';
  static const _keyData = 'timetable_cache_data';

  static final TimetableCacheService _instance =
      TimetableCacheService._internal();
  factory TimetableCacheService() => _instance;
  TimetableCacheService._internal();

  /// Fetches today's classes from Firestore, stores them locally, and returns
  /// the list. Returns cached data if Firestore is unavailable and the cache
  /// is from today.
  Future<List<Map<String, dynamic>>> fetchAndCacheToday() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return [];

    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());

    try {
      // ── Try Firestore first ───────────────────────────────────────────────
      final days = [
        'Monday', 'Tuesday', 'Wednesday', 'Thursday',
        'Friday', 'Saturday', 'Sunday',
      ];
      final todayName = days[DateTime.now().weekday - 1];

      final snapshot = await FirebaseFirestore.instance
          .collection('timetables')
          .where('facultyId', isEqualTo: uid)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        print('[TimetableCache] No timetable found in Firestore for $uid');
        return await _loadFromCache(todayKey);
      }

      final data = snapshot.docs.first.data();
      final schedule = data['schedule'] as Map<String, dynamic>? ?? {};
      final todayClasses = (schedule[todayName] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();

      print('[TimetableCache] Fetched ${todayClasses.length} classes for $todayName from Firestore');

      // ── Persist to device ─────────────────────────────────────────────────
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyDate, todayKey);
      await prefs.setString(_keyData, jsonEncode(todayClasses));
      print('[TimetableCache] Saved to local cache for $todayKey');

      return todayClasses;
    } catch (e) {
      print('[TimetableCache] Firestore fetch failed: $e — falling back to cache');
      return await _loadFromCache(todayKey);
    }
  }

  /// Loads today's classes from the local device cache.
  /// Returns an empty list if no cache or the cache is stale (different day).
  Future<List<Map<String, dynamic>>> _loadFromCache(String todayKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedDate = prefs.getString(_keyDate);
      final cachedJson = prefs.getString(_keyData);

      if (cachedDate == todayKey && cachedJson != null) {
        final classes = (jsonDecode(cachedJson) as List<dynamic>)
            .cast<Map<String, dynamic>>();
        print('[TimetableCache] Loaded ${classes.length} classes from cache for $todayKey');
        return classes;
      } else {
        print('[TimetableCache] Cache miss — date: $cachedDate, today: $todayKey');
        return [];
      }
    } catch (e) {
      print('[TimetableCache] Cache load error: $e');
      return [];
    }
  }

  /// Returns today's cached classes without hitting Firestore.
  /// Used on app open when we just want to reschedule from what's already local.
  Future<List<Map<String, dynamic>>> loadTodayFromCache() async {
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return await _loadFromCache(todayKey);
  }

  /// Clears the local cache (e.g. on logout).
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyDate);
    await prefs.remove(_keyData);
    print('[TimetableCache] Cache cleared');
  }
}
