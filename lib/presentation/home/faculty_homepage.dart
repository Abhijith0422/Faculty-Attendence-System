import 'package:faculty_assistance_system/custom/home_appbar.dart';
import 'package:faculty_assistance_system/presentation/home/widgets/checkin.dart';
import 'package:faculty_assistance_system/presentation/home/widgets/class_overview.dart';
import 'package:faculty_assistance_system/presentation/home/widgets/quick_actions.dart';
import 'package:faculty_assistance_system/presentation/home/widgets/recent_activity.dart';
import 'package:faculty_assistance_system/presentation/home/widgets/smart_suggestions.dart';
import 'package:flutter/material.dart';

class FacultyHomepage extends StatelessWidget {
  const FacultyHomepage({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF5F7FA), // Light grey-blue background
      child: RefreshIndicator(
        onRefresh: () async {
          // Simulate a reload delay
          await Future.delayed(const Duration(seconds: 2));
        },
        color: const Color(0xFF1565C0), // Darker Blue for the spinner
        backgroundColor: Colors.white,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          child: Stack(
            children: [
              // 1. Custom Header Background
              const HomeAppbar(),

              // 2. Main Content
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 260, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Main Action Card (Check-IN)
                    CheckinContainer(),

                    const SizedBox(height: 24),

                    // Today's classes
                    ClassOverviewCard(),

                    const SizedBox(height: 24),

                    // Quick Actions
                    QuickActionIcons(),

                    // Smart Suggestions
                    SmartSuggestions(),

                    // Recent Activity
                    RecentActivityLogs(),

                    const SizedBox(height: 120), // Bottom padding for Nav Bar
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
