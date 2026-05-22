import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

// Top-level function for background action handling
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) async {
  // Ensure binding is initialized for background isolate
  WidgetsFlutterBinding.ensureInitialized();

  print('BACKGROUND HANDLER: ActionId=${notificationResponse.actionId}, Payload=${notificationResponse.payload}');

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
      print('BACKGROUND HANDLER: Firebase initialized');
    }

    if (notificationResponse.payload != null &&
        (notificationResponse.actionId == 'accept_sub' ||
            notificationResponse.actionId == 'reject_sub')) {
      
      final leaveId = notificationResponse.payload!;
      final status = notificationResponse.actionId == 'accept_sub' ? 'accepted' : 'rejected';
      
      print('BACKGROUND HANDLER: Updating $leaveId to $status');

      await FirebaseFirestore.instance.collection('leaves').doc(leaveId).update({
        'substituteStatus': status,
      });
      print('BACKGROUND HANDLER: Update successful');
    }
  } catch (e) {
    print('BACKGROUND HANDLER ERROR: $e');
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // Changed channel ID to force update settings on device
  static const _channelId = 'fas_channel_v2';
  static const _channelName = 'Faculty Assistance V2';
  static const _channelDesc = 'Leave, substitution and timetable notifications';

  // Notification ID ranges
  // 0–999: leave/substitution (immediate)
  // 1000+ : timetable (zonedSchedule + timer fallback)

  // Dart Timers used as in-app fallback — cancelled on dispose
  final List<Timer> _timetableTimers = [];

  // Android notification details for timetable alerts
  static const _timetableAndroidDetails = AndroidNotificationDetails(
    _channelId,
    _channelName,
    channelDescription: _channelDesc,
    importance: Importance.max,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
    category: AndroidNotificationCategory.reminder,
  );
  static const _timetableDetails = NotificationDetails(android: _timetableAndroidDetails);

  Future<void> init() async {
    tz.initializeTimeZones();
    // Set local timezone to IST
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Create Android notification channel
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);

    // Request Android 13+ notification permission
    if (Platform.isAndroid) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      if (androidPlugin != null) {
        // Request basic notification permission
        final granted = await androidPlugin.requestNotificationsPermission();
        print('Notification Permission Granted: $granted');
        
        // Request exact alarm permission (critical for Android 12+)
        // This might redirect user to settings if available
        try {
          final exactGranted = await androidPlugin.requestExactAlarmsPermission();
          print('Exact Alarm Permission Granted: $exactGranted');
        } catch (_) {
          // Some older android versions don't support/need this call
        }
      }

      // Request battery optimization exemption so AlarmManager alarms are not
      // deferred or killed by Doze mode / aggressive OEM battery management.
      await _requestBatteryOptimizationExemption();
    }
  }

  Future<void> _requestBatteryOptimizationExemption() async {
    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      print('Battery optimization already ignored: ${status.isGranted}');
      if (!status.isGranted) {
        final result = await Permission.ignoreBatteryOptimizations.request();
        print('Battery optimization exemption granted: ${result.isGranted}');
      }
    } catch (e) {
      print('Battery optimization exemption request failed: $e');
    }
  }

  // Handle foreground/background action clicks (App opens if showsUserInterface: true)
  void _onNotificationResponse(NotificationResponse details) async {
    final payload = details.payload;
    if (payload != null && (details.actionId == 'accept_sub' || details.actionId == 'reject_sub')) {
      // Create user context key
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        print('User not logged in - cannot update substitution');
        return;
      }

      final status = details.actionId == 'accept_sub' ? 'accepted' : 'rejected';
      try {
        await FirebaseFirestore.instance.collection('leaves').doc(payload).update({
          'substituteStatus': status,
        });
        
        // Clear the notification explicitly if not auto-cancelled
        await _plugin.cancel(details.id ?? 0);
        print('Foreground action: Substitution $status for leave $payload');
      } catch (e) {
        print('Error updating substitution in foreground: $e');
      }
    } else {
      print('Notification clicked with no actionable payload or ID: ${details.actionId}');
    }
  }

  /// Show substitution request with actions
  Future<void> showSubstitutionRequest({
    required int id,
    required String requesterName,
    required String subject,
    required String date,
    required String time,
    required String leaveId,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      actions: [
        AndroidNotificationAction(
          'accept_sub',
          'Accept',
          showsUserInterface: true, // Open app to ensure Auth state is active
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          'reject_sub',
          'Reject',
          showsUserInterface: true, // Open app to ensure Auth state is active
          cancelNotification: true,
        ),
      ],
    );
    const details = NotificationDetails(android: androidDetails);
    
    await _plugin.show(
      id,
      'Substitution Request',
      '$requesterName asks you covering $subject on $date ($time).',
      details,
      payload: leaveId,
    );
  }

  /// Show an immediate notification (for FCM foreground and leave listeners)
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const details = NotificationDetails(android: androidDetails);
    await _plugin.show(id, title, body, details);
  }

  /// Cancel all pending timetable timers and AlarmManager alarms.
  Future<void> cancelTimetableTimers() async {
    for (final t in _timetableTimers) {
      t.cancel();
    }
    _timetableTimers.clear();
    // Cancel AlarmManager-scheduled notifications (IDs 1000–1099)
    for (int i = 1000; i < 1100; i++) {
      await _plugin.cancel(i);
    }
    print('Timetable timers and scheduled alarms cleared.');
  }

  /// Schedule class notifications using a hybrid strategy:
  ///
  /// 1. [zonedSchedule] — registers with Android AlarmManager so the
  ///    notification fires even when the app is fully closed.
  /// 2. Dart [Timer] — fires while the app is open, cancels the pending
  ///    AlarmManager alarm first to prevent duplicate notifications.
  Future<void> scheduleClassNotifications(
    List<Map<String, dynamic>> todayClasses,
  ) async {
    await cancelTimetableTimers();

    for (int i = 0; i < todayClasses.length; i++) {
      final cls = todayClasses[i];
      final originalTimeStr = cls['time'] as String? ?? '';
      final timeStr = originalTimeStr.split('-').first.trim();

      final subject = cls['subject'] as String? ?? 'Class';
      final room = cls['room'] as String? ?? '';
      final roomStr = room.isNotEmpty ? ' — Room $room' : '';

      print('Parsing time for "$subject": "$timeStr" (original: "$originalTimeStr")');

      final classTime = _parseTime(timeStr);
      if (classTime == null) {
        print('Failed to parse time for $subject');
        continue;
      }

      final now = DateTime.now();
      final tzNow = tz.TZDateTime.now(tz.local);

      // ── IDs ──────────────────────────────────────
      final warnId = 1000 + (i * 2);
      final onTimeId = 1000 + (i * 2) + 1;

      // ── 5-minute warning ──────────────────────────
      final fiveMinBefore = classTime.subtract(const Duration(minutes: 5));
      final warningDelay = fiveMinBefore.difference(now);

      if (!warningDelay.isNegative) {
        // AlarmManager alarm (fires even if app is closed)
        final tzWarn = tz.TZDateTime(
            tz.local, tzNow.year, tzNow.month, tzNow.day,
            fiveMinBefore.hour, fiveMinBefore.minute);
        try {
          await _plugin.zonedSchedule(
            warnId,
            '⏰ Class in 5 minutes',
            '$subject$roomStr',
            tzWarn,
            _timetableDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.wallClockTime,
          );
          print('📅 AlarmManager alarm set: 5-min warning "$subject" at $tzWarn');
        } catch (e) {
          print('❌ zonedSchedule error (warn) for $subject: $e');
        }

        // In-app Timer fallback — cancels AlarmManager alarm then fires immediately
        _timetableTimers.add(Timer(warningDelay, () async {
          await _plugin.cancel(warnId); // prevent duplicate from AlarmManager
          await showNotification(
            id: warnId,
            title: '⏰ Class in 5 minutes',
            body: '$subject$roomStr',
          );
          print('🔔 Timer fired: 5-min warning for $subject');
        }));
        print('⏱ Timer set: 5-min warning for "$subject" fires in ${warningDelay.inSeconds}s');
      }

      // ── On-time alert ─────────────────────────────
      final onTimeDelay = classTime.difference(now);

      if (!onTimeDelay.isNegative) {
        // AlarmManager alarm
        final tzOnTime = tz.TZDateTime(
            tz.local, tzNow.year, tzNow.month, tzNow.day,
            classTime.hour, classTime.minute);
        try {
          await _plugin.zonedSchedule(
            onTimeId,
            '🔔 Class Starting Now',
            '$subject$roomStr',
            tzOnTime,
            _timetableDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.wallClockTime,
          );
          print('📅 AlarmManager alarm set: on-time "$subject" at $tzOnTime');
        } catch (e) {
          print('❌ zonedSchedule error (on-time) for $subject: $e');
        }

        // In-app Timer fallback
        _timetableTimers.add(Timer(onTimeDelay, () async {
          await _plugin.cancel(onTimeId);
          await showNotification(
            id: onTimeId,
            title: '🔔 Class Starting Now',
            body: '$subject$roomStr',
          );
          print('🔔 Timer fired: on-time alert for $subject');
        }));
        print('⏱ Timer set: on-time alert for "$subject" fires in ${onTimeDelay.inSeconds}s');
      }
    }
  }

  /// Parses time strings like "9:00 AM", "09:00", "14:30" into today's [DateTime]
  DateTime? _parseTime(String timeStr) {
    try {
      final now = DateTime.now();
      timeStr = timeStr.trim().toUpperCase();

      int hour, minute;

      if (timeStr.contains('AM') || timeStr.contains('PM')) {
        // 12-hour format: "9:00 AM" or "09:00AM"
        final isPM = timeStr.contains('PM');
        final cleaned = timeStr
            .replaceAll('AM', '')
            .replaceAll('PM', '')
            .trim();
        final parts = cleaned.split(':');
        hour = int.parse(parts[0]);
        minute = parts.length > 1 ? int.parse(parts[1]) : 0;
        if (isPM && hour != 12) hour += 12;
        if (!isPM && hour == 12) hour = 0;
      } else {
        // 24-hour format: "09:00" or "14:30"
        final parts = timeStr.split(':');
        hour = int.parse(parts[0]);
        minute = parts.length > 1 ? int.parse(parts[1]) : 0;
      }

      return DateTime(now.year, now.month, now.day, hour, minute);
    } catch (_) {
      return null;
    }
  }
}
