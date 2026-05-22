import 'package:flutter/material.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class ClassOverviewCard extends StatelessWidget {
  const ClassOverviewCard({super.key});

  // Parses "9:00 AM", "9:00 PM", "14:30" etc. into minutes since midnight.
  int _toMinutes(String t) {
    t = t.trim().toUpperCase();
    final isPM = t.contains('PM');
    final isAM = t.contains('AM');
    t = t.replaceAll('AM', '').replaceAll('PM', '').trim();
    final segments = t.split(':');
    int h = int.parse(segments[0]);
    final int m = segments.length > 1 ? int.parse(segments[1]) : 0;
    if (isPM && h != 12) h += 12;
    if (isAM && h == 12) h = 0;
    return h * 60 + m;
  }

  // Returns true if the current time falls within the class time range.
  bool _isClassActive(String timeStr) {
    try {
      final now = TimeOfDay.now();
      final nowMinutes = now.hour * 60 + now.minute;
      final parts = timeStr.split('-');
      final startMin = _toMinutes(parts[0]);
      final endMin = parts.length > 1 ? _toMinutes(parts[1]) : startMin + 60;
      return nowMinutes >= startMin && nowMinutes < endMin;
    } catch (_) {
      return false;
    }
  }

  // Returns true if the class has already ended.
  bool _isClassPast(String timeStr) {
    try {
      final now = TimeOfDay.now();
      final nowMinutes = now.hour * 60 + now.minute;
      final parts = timeStr.split('-');
      final endMin = parts.length > 1
          ? _toMinutes(parts[1])
          : _toMinutes(parts[0]) + 60;
      return nowMinutes >= endMin;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    // Title-case today name to match Firestore schedule keys (e.g. "Monday")
    final String today = DateFormat('EEEE').format(DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Text(
            'Today\'s Classes',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1A237E),
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        user == null
            ? const Center(child: Text('Please log in'))
            : StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('timetables')
                    .where('facultyId', isEqualTo: user.uid)
                    .limit(1)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return _buildEmptyState('No timetable assigned');
                  }

                  final data = snapshot.data!.docs.first.data()
                      as Map<String, dynamic>;
                  final schedule =
                      data['schedule'] as Map<String, dynamic>? ?? {};
                  final todayClasses =
                      (schedule[today] as List<dynamic>?) ?? [];

                  if (todayClasses.isEmpty) {
                    return _buildEmptyState('No classes scheduled for today');
                  }

                  // Filter out past classes, sort active first then chronologically.
                  final upcoming = todayClasses
                      .where((c) => !_isClassPast((c as Map)['time'] ?? ''))
                      .toList()
                    ..sort((a, b) {
                      final aActive =
                          _isClassActive((a as Map)['time'] ?? '') ? 0 : 1;
                      final bActive =
                          _isClassActive((b as Map)['time'] ?? '') ? 0 : 1;
                      if (aActive != bActive) return aActive.compareTo(bActive);
                      try {
                        return _toMinutes(
                                (a as Map)['time'].toString().split('-')[0])
                            .compareTo(_toMinutes(
                                (b as Map)['time'].toString().split('-')[0]));
                      } catch (_) {
                        return 0;
                      }
                    });

                  if (upcoming.isEmpty) {
                    return _buildEmptyState('No more classes today');
                  }

                  return Column(
                    children: upcoming.map((cls) {
                      final c = cls as Map<String, dynamic>;
                      final timeStr = c['time'] as String? ?? '';
                      final isActive = _isClassActive(timeStr);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: _buildClassItem(
                          subject: c['subject'] ?? 'Unknown Subject',
                          time: timeStr,
                          room: c['room'] ?? '',
                          isActive: isActive,
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
        if (user != null) ...[
          const SizedBox(height: 8.0),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.check_circle_outline, size: 20),
              label: const Text('Attendance'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1A237E),
                elevation: 0,
                side: BorderSide(color: Colors.grey.shade300),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12.0),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.event_busy_rounded, size: 40, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade400,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClassItem({
    required String subject,
    required String time,
    required String room,
    required bool isActive,
  }) {
    // Display only the start time in the icon box
    final displayTime = time.split('-').first.trim();

    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: isActive
            ? Border.all(color: const Color(0xFF1A237E), width: 1.5)
            : Border.all(color: Colors.grey.shade100),
      ),
      child: Row(
        children: [
          Container(
            height: 50,
            width: 50,
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF1A237E).withOpacity(0.1)
                  : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                displayTime,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isActive
                      ? const Color(0xFF1A237E)
                      : Colors.grey.shade600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subject,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A237E),
                  ),
                ),
                const SizedBox(height: 4.0),
                Row(
                  children: [
                    if (room.isNotEmpty) ...[
                      Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 4.0),
                      Text(
                        'Room $room',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 8.0),
                    ],
                    Icon(
                      Icons.access_time_rounded,
                      size: 14,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4.0),
                    Expanded(
                      child: Text(
                        time,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                    if (isActive)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'NOW',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
