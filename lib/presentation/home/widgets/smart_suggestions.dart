import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class SmartSuggestions extends StatelessWidget {
  const SmartSuggestions({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Text(
            'Smart Suggestions',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A237E),
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        SizedBox(
          height: 100, // Adjusted height to fit cards with shadow
          child: user == null
              ? _buildStaticSuggestionsList()
              : StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('timetables')
                      .where('facultyId', isEqualTo: user.uid)
                      .limit(1)
                      .snapshots(),
                  builder: (context, snapshot) {
                    // Show static list while loading or on error to avoid empty space
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError ||
                        !snapshot.hasData ||
                        snapshot.data!.docs.isEmpty) {
                      return _buildStaticSuggestionsList();
                    }

                    final data =
                        snapshot.data!.docs.first.data() as Map<String, dynamic>;
                    final schedule =
                        data['schedule'] as Map<String, dynamic>? ?? {};

                    final suggestions = _generateSuggestions(schedule);

                    return ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: suggestions.length,
                      itemBuilder: (context, index) {
                        final s = suggestions[index];
                        return Padding(
                          padding: const EdgeInsets.only(
                              right: 16.0, bottom: 8.0),
                          child: _buildSuggestionCard(
                            icon: s['icon'] as IconData,
                            title: s['title'] as String,
                            description: s['description'] as String,
                            color: s['color'] as Color,
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildStaticSuggestionsList() {
    final suggestions = [
      {
        'icon': Icons.thumb_up_alt_outlined,
        'title': 'Welcome Back!',
        'description': 'Check your schedule for updates.',
        'color': Colors.blue,
      },
    ];
    return ListView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      children: suggestions
          .map((s) => Padding(
                padding: const EdgeInsets.only(right: 16.0, bottom: 8.0),
                child: _buildSuggestionCard(
                  icon: s['icon'] as IconData,
                  title: s['title'] as String,
                  description: s['description'] as String,
                  color: s['color'] as Color,
                ),
              ))
          .toList(),
    );
  }

  List<Map<String, dynamic>> _generateSuggestions(
      Map<String, dynamic> schedule) {
    final now = DateTime.now();
    final dayName = DateFormat('EEEE').format(now);

    final List<Map<String, dynamic>> result = [];

    // Timetable suggestion
    if (schedule.containsKey(dayName)) {
      final classes = (schedule[dayName] as List<dynamic>?) ?? [];

      Map<String, dynamic>? nextClass;
      int minDiff = 999999;

      for (var c in classes) {
        if (c is! Map<String, dynamic>) continue;
        final timeStr = c['time'] as String?;
        if (timeStr == null) continue;

        final start = _parseStartTime(timeStr);
        if (start == null) continue;

        final diff = start.difference(now).inMinutes;
        // Check for classes starting in the future
        if (diff > 0 && diff < minDiff) {
          minDiff = diff;
          nextClass = c;
        }
      }

      if (nextClass != null) {
        String timeText;
        if (minDiff < 60) {
          timeText = 'in $minDiff minutes';
        } else {
          final hours = minDiff ~/ 60;
          final mins = minDiff % 60;
          if (mins > 0) {
            timeText = 'in ${hours}h ${mins}m';
          } else {
            timeText = 'in $hours hours';
          }
        }

        result.add({
          'icon': Icons.schedule,
          'title': 'Class $timeText',
          'description':
              '${nextClass['subject'] ?? 'Class'} - ${nextClass['room'] ?? 'Room TBD'}',
          'color': const Color(0xFF1E90FF),
        });
      } else {
        // No more classes today
        result.add({
          'icon': Icons.check_circle_outline,
          'title': 'No upcoming classes',
          'description': 'You are done for the day!',
          'color': Colors.green,
        });
      }
    } else {
      // No schedule for today (e.g. Sunday)
      result.add({
        'icon': Icons.weekend,
        'title': 'No classes today',
        'description': 'Enjoy your day off!',
        'color': Colors.orange,
      });
    }

    // Add attendance alert
    result.add({
      'icon': Icons.trending_down,
      'title': 'Low attendance alert',
      'description': 'CS204 - Only 45% present',
      'color': const Color(0xFFFF6B6B),
    });

    return result;
  }

  DateTime? _parseStartTime(String timeStr) {
    // Expected format examples: "09:00 - 10:00", "9:00 AM - 10:00 AM"
    try {
      final part = timeStr.split('-')[0].trim();
      final now = DateTime.now();

      DateTime dt;
      // Simple heuristic to detect if AM/PM is present
      if (part.toUpperCase().contains('AM') ||
          part.toUpperCase().contains('PM')) {
        // Try parsing with AM/PM
        // Using loose parsing if possible, but DateFormat is strict
        // Assume format is like "9:00 AM"
        dt = DateFormat('h:mm a').parse(part);
      } else {
        // Assume 24-hour format "09:00" or "9:00"
        dt = DateFormat('H:mm').parse(part);
      }

      return DateTime(now.year, now.month, now.day, dt.hour, dt.minute);
    } catch (e) {
      // debugPrint('Error parsing time: $timeStr');
      return null;
    }
  }

  Widget _buildSuggestionCard({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
  }) {
    return Container(
      width: 260, // Fixed width for horizontal scrolling cards
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20.0),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              height: 48,
              width: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Center(child: Icon(icon, color: color, size: 24)),
            ),
            const SizedBox(width: 16.0),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A237E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}