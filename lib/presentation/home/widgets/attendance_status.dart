import 'dart:async';
import 'package:faculty_assistance_system/services/attendance_service.dart';
import 'package:faculty_assistance_system/services/location_service.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AttendanceStatusSnapshot extends StatefulWidget {
  const AttendanceStatusSnapshot({super.key});

  @override
  State<AttendanceStatusSnapshot> createState() =>
      _AttendanceStatusSnapshotState();
}

class _AttendanceStatusSnapshotState extends State<AttendanceStatusSnapshot> {
  final AttendanceService _attendanceService = AttendanceService();
  final LocationService _locationService = LocationService();

  bool _isInsideCampus = false;
  Timer? _locationTimer;

  @override
  void initState() {
    super.initState();
    _checkLocation();
    // Check location every 30 seconds
    _locationTimer = Timer.periodic(Duration(seconds: 30), (timer) {
      _checkLocation();
    });
  }

  Future<void> _checkLocation() async {
    try {
      final isInside = await _locationService.isWithinRadius();
      if (mounted) {
        setState(() {
          _isInsideCampus = isInside;
        });
      }
    } catch (e) {
      if (mounted) {
        // Optionally handle location error (e.g. disabled)
        // For UI cleanliness, we might default to false or keep previous state
      }
    }
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: StreamBuilder<DocumentSnapshot>(
            stream: _attendanceService.getTodayAttendance(),
            builder: (context, snapshot) {
              String statusText = 'Not Checked-in';
              String timeText = '--:--';
              bool isCheckedIn = false;
              bool isCheckedOut = false;

              if (snapshot.hasData && snapshot.data!.exists) {
                final data = snapshot.data!.data() as Map<String, dynamic>;
                if (data['checkInTime'] != null) {
                  isCheckedIn = true;
                  statusText = 'Checked-in';
                  timeText = data['checkInTime'];
                }
                if (data['checkOutTime'] != null) {
                  isCheckedOut = true;
                  statusText = 'Checked-out';
                  timeText = data['checkOutTime'];
                }
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Attendance Status',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF012E6F),
                        ),
                      ),
                      Icon(
                        Icons.info_outline,
                        color: Color(0xFF1E90FF),
                        size: 20,
                      ),
                    ],
                  ),
                  SizedBox(height: 16.0),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildStatusItem(
                        'Current Status',
                        statusText,
                        isCheckedOut
                            ? Colors.purple
                            : (isCheckedIn ? Colors.green : Colors.red),
                        isCheckedOut
                            ? Icons.task_alt
                            : (isCheckedIn ? Icons.check_circle : Icons.cancel),
                      ),
                      _buildStatusItem(
                        isCheckedOut
                            ? 'Check-out Time'
                            : (isCheckedIn ? 'Check-in Time' : 'Last Action'),
                        timeText,
                        Color(0xFF1E90FF),
                        Icons.access_time,
                      ),
                    ],
                  ),
                  SizedBox(height: 16.0),
                  Container(
                    padding: EdgeInsets.all(12.0),
                    decoration: BoxDecoration(
                      color: _isInsideCampus
                          ? Colors.green.withOpacity(0.1)
                          : Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(
                        color: _isInsideCampus ? Colors.green : Colors.red,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isInsideCampus ? Icons.check_circle : Icons.warning,
                          color: _isInsideCampus ? Colors.green : Colors.red,
                          size: 18,
                        ),
                        SizedBox(width: 8.0),
                        Expanded(
                          child: Text(
                            _isInsideCampus
                                ? 'Location verified - Inside campus'
                                : 'Warning - Outside campus boundary',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _isInsideCampus
                                  ? Colors.green
                                  : Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStatusItem(
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade600,
          ),
        ),
        SizedBox(height: 6.0),
        Row(
          children: [
            Icon(icon, color: color, size: 18),
            SizedBox(width: 6.0),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
