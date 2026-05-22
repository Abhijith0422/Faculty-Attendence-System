import 'package:flutter/material.dart';
import 'package:faculty_assistance_system/services/attendance_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class RecentActivityLogs extends StatelessWidget {
  const RecentActivityLogs({super.key});

  @override
  Widget build(BuildContext context) {
    final AttendanceService attendanceService = AttendanceService();
    final String todayDate = DateFormat('yyyy-MM-dd').format(DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Text(
            'Recent Activity',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1A237E),
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        StreamBuilder<DocumentSnapshot>(
          stream: attendanceService.getTodayAttendance(),
          builder: (context, snapshot) {
            final List<Map<String, dynamic>> activities = [];

            if (snapshot.hasData && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>;

              // Add Check-out activity if exists (reverse chronological order usually preferred)
              if (data['checkOutTime'] != null) {
                activities.add({
                  'icon': Icons.logout_rounded,
                  'title': 'Checked Out',
                  'subtitle': '$todayDate • ${data['checkOutTime']}',
                  'color': const Color(0xFF6C63FF),
                });
              }

              // Add Check-in activity if exists
              if (data['checkInTime'] != null) {
                activities.add({
                  'icon': Icons.login_rounded,
                  'title': 'Checked In',
                  'subtitle': '$todayDate • ${data['checkInTime']}',
                  'color': const Color(0xFF00C853),
                });
              }
            }

            if (activities.isEmpty) {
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
                    Icon(
                      Icons.history_toggle_off_rounded,
                      size: 40,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No Activity Yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade400,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Column(
              children: List.generate(activities.length, (index) {
                final activity = activities[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: _buildActivityItem(
                    icon: activity['icon'] as IconData,
                    title: activity['title'] as String,
                    subtitle: activity['subtitle'] as String,
                    color: activity['color'] as Color,
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }

  Widget _buildActivityItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            height: 48,
            width: 48,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(child: Icon(icon, color: color, size: 24)),
          ),
          const SizedBox(width: 16.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A237E),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Colors.grey.shade300),
        ],
      ),
    );
  }
}
