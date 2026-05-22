import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:faculty_assistance_system/presentation/home/dashboard_tab.dart';
import 'package:faculty_assistance_system/presentation/leave/leave_dashboard.dart';
import 'package:faculty_assistance_system/presentation/profile/profile_page.dart';
import 'package:faculty_assistance_system/presentation/timetable/timetable_page.dart';
import 'package:faculty_assistance_system/services/notification_service.dart';
import 'package:faculty_assistance_system/services/timetable_cache_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _page = 0;
  final GlobalKey<CurvedNavigationBarState> _bottomNavigationKey = GlobalKey();

  StreamSubscription? _leaveSubscription;
  StreamSubscription? _substitutionRequestSubscription;
  StreamSubscription? _timetableSubscription;

  final List<Widget> _pages = [
    const DashboardTab(),
    const LeaveDashboard(),
    const TimetablePage(),
    const ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _saveFcmToken();
    _listenToLeaveChanges();
    _listenToSubstitutionRequests();
    _listenToTimetableChanges();
    _scheduleTodaysTimetable();
  }

  /// Save FCM token to Firestore so Cloud Functions can address this device
  Future<void> _saveFcmToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).update({
          'fcmToken': token,
        });
      }
      // Refresh token if it changes (e.g., after reinstall)
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        FirebaseFirestore.instance.collection('users').doc(uid).update({
          'fcmToken': newToken,
        });
      });
    } catch (_) {}
  }

  /// Listen to own leave documents for status changes → show local notification
  /// (covers when app is open)
  void _listenToLeaveChanges() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Track previously seen statuses to avoid re-notifying on subscribe
    final Map<String, String> _seenLeaveStatuses = {};
    final Map<String, String> _seenSubStatuses = {};

    _leaveSubscription = FirebaseFirestore.instance
        .collection('leaves')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .listen((snapshot) {
          for (final change in snapshot.docChanges) {
            if (change.type == DocumentChangeType.modified) {
              final data = change.doc.data()!;
              final id = change.doc.id;
              final leaveType = data['leaveType'] ?? 'Leave';

              // Leave status change
              final newStatus = data['status'] as String? ?? '';
              final prevStatus = _seenLeaveStatuses[id];
              if (prevStatus != null &&
                  prevStatus != newStatus &&
                  newStatus != 'pending') {
                NotificationService().showNotification(
                  id: id.hashCode,
                  title: newStatus == 'approved'
                      ? '✅ Leave Approved'
                      : '❌ Leave Rejected',
                  body: 'Your $leaveType leave request has been $newStatus.',
                );
              }
              _seenLeaveStatuses[id] = newStatus;

              // Substitution status change (notifies requester when sub responds)
              final newSubStatus = data['substituteStatus'] as String? ?? '';
              final prevSubStatus = _seenSubStatuses[id];
              final subName = data['substituteName'] ?? 'Your substitute';
              if (prevSubStatus != null &&
                  prevSubStatus != newSubStatus &&
                  newSubStatus != 'pending' &&
                  newSubStatus != 'not-required') {
                NotificationService().showNotification(
                  id: id.hashCode + 1,
                  title: newSubStatus == 'accepted'
                      ? '✅ Substitution Accepted'
                      : '❌ Substitution Rejected',
                  body: '$subName has $newSubStatus your substitution request.',
                );
              }
              _seenSubStatuses[id] = newSubStatus;
            } else if (change.type == DocumentChangeType.added) {
              // Seed initial states silently
              final data = change.doc.data()!;
              final id = change.doc.id;
              _seenLeaveStatuses[id] = data['status'] ?? '';
              _seenSubStatuses[id] = data['substituteStatus'] ?? '';
            }
          }
        });
  }

  /// Listen for incoming substitution requests assigned to me
  void _listenToSubstitutionRequests() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final Set<String> _notifiedRequestIds = {};

    _substitutionRequestSubscription = FirebaseFirestore.instance
        .collection('leaves')
        .where('substituteId', isEqualTo: uid)
        .where('substituteStatus', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
      for (final change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added ||
            change.type == DocumentChangeType.modified) {
          
          final data = change.doc.data()!;
          final leaveId = change.doc.id;
          
          // Avoid duplicate notifications in same session for same doc
          // Note: On app restart, added events fire for all matches, causing notifications.
             
          final requesterName = data['userName'] ?? 'Colleague';
          final leaveType = data['leaveType'] ?? 'Leave';
          
          DateTime? fromDate;
          try {
            fromDate = (data['fromDate'] as Timestamp).toDate();
          } catch (_) {}
          
          final dateStr = fromDate != null 
              ? "${fromDate.day}/${fromDate.month}/${fromDate.year}" 
              : "Unknown Date";

          NotificationService().showSubstitutionRequest(
            id: leaveId.hashCode,
            requesterName: requesterName,
            subject: '$leaveType Coverage',
            date: dateStr,
            time: 'Full Day',
            leaveId: leaveId,
          );
          
          _notifiedRequestIds.add(leaveId);
        }
      }
    });
  }

  /// Listen for real-time timetable changes in Firestore.
  /// When the timetable document is updated, the local cache is refreshed
  /// and class notifications are rescheduled immediately.
  void _listenToTimetableChanges() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    bool _isFirstSnapshot = true;

    _timetableSubscription = FirebaseFirestore.instance
        .collection('timetables')
        .where('facultyId', isEqualTo: uid)
        .limit(1)
        .snapshots()
        .listen((snapshot) async {
      if (snapshot.docs.isEmpty) return;

      // Skip the first snapshot — that's just the initial load, already
      // handled by _scheduleTodaysTimetable().
      if (_isFirstSnapshot) {
        _isFirstSnapshot = false;
        return;
      }

      print('[TimetableListener] Timetable changed in Firestore — refreshing cache & notifications.');

      // Re-fetch from Firestore, update local cache, and reschedule.
      final classes = await TimetableCacheService().fetchAndCacheToday();
      if (classes.isNotEmpty) {
        await NotificationService().scheduleClassNotifications(classes);
        print('[TimetableListener] Rescheduled ${classes.length} class notification(s).');
      } else {
        print('[TimetableListener] No classes for today after timetable update.');
      }
    });
  }

  /// On app open: try to reschedule from the local cache first (instant, no
  /// network needed). If no cache exists for today, fall back to Firestore.
  /// The authoritative scheduling happens on Check-in via TimetableCacheService.
  Future<void> _scheduleTodaysTimetable() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      // 1. Try loading from local device cache
      List<Map<String, dynamic>> todayClasses =
          await TimetableCacheService().loadTodayFromCache();

      if (todayClasses.isNotEmpty) {
        print('[MainLayout] Rescheduling from local cache: ${todayClasses.length} class(es)');
      } else {
        // 2. Cache empty (first run / new day) — fetch from Firestore and cache
        print('[MainLayout] No local cache — fetching from Firestore...');
        todayClasses = await TimetableCacheService().fetchAndCacheToday();
      }

      if (todayClasses.isEmpty) {
        print('[MainLayout] No classes found for today.');
        return;
      }

      for (final cls in todayClasses) {
        print('[MainLayout] Class: $cls');
      }

      await NotificationService().scheduleClassNotifications(todayClasses);
    } catch (e) {
      print('[MainLayout] Error scheduling timetable: $e');
    }
  }

  @override
  void dispose() {
    _leaveSubscription?.cancel();
    _substitutionRequestSubscription?.cancel();
    _timetableSubscription?.cancel();
    NotificationService().cancelTimetableTimers(); // fire-and-forget is fine on dispose
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.grey.shade50,
      appBar: null,
      bottomNavigationBar: CurvedNavigationBar(
        key: _bottomNavigationKey,
        index: 0,
        height: 60.0,
        items: <Widget>[
          Icon(Icons.home_outlined, size: 30, color: Colors.white),
          Icon(
            Icons.assignment_turned_in_outlined,
            size: 30,
            color: Colors.white,
          ),
          Icon(Icons.calendar_today_outlined, size: 30, color: Colors.white),
          Icon(Icons.person_outline, size: 30, color: Colors.white),
        ],
        color: const Color(0xFF012E6F),
        buttonBackgroundColor: const Color(0xFF012E6F),
        backgroundColor: Colors.transparent,
        animationCurve: Curves.easeInOut,
        animationDuration: const Duration(milliseconds: 600),
        onTap: (index) {
          setState(() {
            _page = index;
          });
        },
        letIndexChange: (index) => true,
      ),
      body: _pages[_page],
    );
  }
}
