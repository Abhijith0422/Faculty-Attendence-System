import 'package:faculty_assistance_system/presentation/timetable/timetable_page.dart';
import 'package:faculty_assistance_system/presentation/leave/leave_dashboard.dart';
import 'package:flutter/material.dart';

class QuickActionIcons extends StatelessWidget {
  const QuickActionIcons({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1A237E),
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        SizedBox(
          height: 100,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            children: [
              // _buildActionButton(
              //   context: context,
              //   icon: Icons.location_on_rounded,
              //   label: 'Location',
              //   color: const Color(0xFFFF6B6B),
              // ),
              _buildActionButton(
                context: context,
                icon: Icons.assignment_rounded,
                label: 'Leave',
                color: const Color(0xFF4ECDC4),
              ),
              _buildActionButton(
                context: context,
                icon: Icons.calendar_month_rounded,
                label: 'Timetable',
                color: const Color(0xFF6C63FF),
              ),
              // _buildActionButton(
              //   context: context,
              //   icon: Icons.people_alt_rounded,
              //   label: 'Students',
              //   color: const Color(0xFFFF9F43),
              // ),
              // _buildActionButton(
              //   context: context,
              //   icon: Icons.bar_chart_rounded,
              //   label: 'Logs',
              //   color: const Color(0xFF26C6DA),
              // ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return GestureDetector(
      onTap: () {
        if (label == 'Timetable') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const TimetablePage()),
          );
        } else if (label == 'Leave') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const LeaveDashboard()),
          );
        }
      },
      child: Container(
        margin: const EdgeInsets.only(right: 16.0),
        width: 72,
        child: Column(
          children: [
            Container(
              height: 60,
              width: 60,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(child: Icon(icon, color: color, size: 28)),
            ),
            const SizedBox(height: 8.0),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
