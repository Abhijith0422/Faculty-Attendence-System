import 'package:faculty_assistance_system/presentation/attendance/camera_screen.dart';
import 'package:faculty_assistance_system/services/notification_service.dart';
import 'package:faculty_assistance_system/services/timetable_cache_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:faculty_assistance_system/services/attendance_service.dart';
import 'package:faculty_assistance_system/services/face_service.dart';
import 'package:faculty_assistance_system/services/location_service.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:io';

class CheckinContainer extends StatefulWidget {
  const CheckinContainer({super.key});

  @override
  State<CheckinContainer> createState() => _CheckinContainerState();
}

class _CheckinContainerState extends State<CheckinContainer> {
  final AttendanceService _attendanceService = AttendanceService();
  final LocationService _locationService = LocationService();
  final FaceService _faceService = FaceService();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _faceService.initialize();
  }

  Future<void> _handleAttendance(String action) async {
    setState(() => _isLoading = true);

    try {
      // 1. Check Location
      final bool isWithinRange = await _locationService.isWithinRadius();

      // For demo purposes, we might want to bypass or mock this if testing indoors far away.
      // But strictly following requirements:
      if (!isWithinRange) {
        if (mounted) {
          _showError('You are not within the college campus (300m radius).');
        }
        setState(() => _isLoading = false);
        return;
      }

      // 3. Face Verification
      if (mounted) {
        final imageFile = await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const CameraScreen()),
        );

        if (imageFile == null) {
          setState(() => _isLoading = false);
          return; // User cancelled camera
        }

        final inputImage = InputImage.fromFilePath(imageFile.path);
        final faces = await _faceService.getFaces(inputImage);

        if (faces.isEmpty) {
          if (mounted) _showError('No face detected. Please try again.');
          setState(() => _isLoading = false);
          return;
        }

        // Verify Identity
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .get();
          if (userDoc.exists && userDoc.data()!.containsKey('face_embedding')) {
            final List<dynamic> storedEmbeddingDynamic = userDoc
                .data()!['face_embedding'];
            final List<double> storedEmbedding = storedEmbeddingDynamic
                .cast<double>();

            // Generate embedding for current face
            final currentEmbedding = await _faceService.getFaceEmbedding(
              File(imageFile.path),
              faces.first,
            );

            if (currentEmbedding != null) {
              final distance = _faceService.euclideanDistance(
                storedEmbedding,
                currentEmbedding,
              );
              print('Face Distance: $distance');

              // Threshold for MobileFaceNet is usually around 0.8 to 1.0 depending on strictness
              if (distance > 1.0) {
                if (mounted) {
                  _showError('Face not recognized! verification failed.');
                }
                setState(() => _isLoading = false);
                return;
              }
            } else {
              if (mounted) _showError('Could not process face image.');
              setState(() => _isLoading = false);
              return;
            }
          } else {
            // Fallback if user hasn't re-enrolled with embedding
            // For strict security, we should block this or ask to re-enroll
            if (mounted) {
              _showError(
                'Please re-enroll your face to enable biometric verification.',
              );
            }
            setState(() => _isLoading = false);
            return;
          }
        }

        // 4. Mark Attendance
        final position = await _locationService.getCurrentPosition();
        await _attendanceService.markAttendance(
          status: action,
          latitude: position.latitude,
          longitude: position.longitude,
        );

        // 5. On Check-in: fetch today's timetable, cache it locally, and
        //    (re)schedule class notifications so they fire even if app is closed.
        if (action == 'Check-in') {
          final classes =
              await TimetableCacheService().fetchAndCacheToday();
          if (classes.isNotEmpty) {
            await NotificationService().scheduleClassNotifications(classes);
            print('[CheckIn] Timetable cached & notifications scheduled for ${classes.length} class(es).');
          } else {
            print('[CheckIn] No classes found for today — no notifications scheduled.');
          }
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$action successful!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } on LocationDisabledException catch (_) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Location Disabled'),
            content: Text(
              'Please enable location services to mark attendance.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Geolocator.openLocationSettings();
                  Navigator.pop(context);
                },
                child: Text('Enable'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  void dispose() {
    _faceService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 0.0,
        vertical: 0.0,
      ), // Padding handled by parent
      child: StreamBuilder(
        stream: _attendanceService.getTodayAttendance(),
        builder: (context, snapshot) {
          bool isCheckedIn = false;
          bool isCheckedOut = false;
          String? checkInTime;
          String? checkOutTime;

          if (snapshot.hasData && snapshot.data!.exists) {
            final data = snapshot.data!.data() as Map<String, dynamic>;
            if (data['checkInTime'] != null) {
              isCheckedIn = true;
              checkInTime = data['checkInTime'];
            }
            if (data['checkOutTime'] != null) {
              isCheckedOut = true;
              checkOutTime = data['checkOutTime'];
            }
          }

          return Container(
            padding: const EdgeInsets.all(24.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24.0),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A237E).withOpacity(0.12),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('EEEE, d MMMM').format(DateTime.now()),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade500,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8.0),
                        Text(
                          isCheckedOut
                              ? 'Day Completed'
                              : isCheckedIn
                              ? 'Checked In'
                              : 'Not Checked In',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: isCheckedOut
                                ? const Color(0xFF6C63FF) // Soft Purple
                                : isCheckedIn
                                ? const Color(0xFF00C853) // Green accent
                                : const Color(0xFF283593), // Indigo
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(14.0),
                      decoration: BoxDecoration(
                        color: isCheckedOut
                            ? const Color(0xFF6C63FF).withOpacity(0.1)
                            : isCheckedIn
                            ? const Color(0xFF00C853).withOpacity(0.1)
                            : const Color(0xFF283593).withOpacity(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isCheckedOut
                            ? Icons.check_circle_rounded
                            : isCheckedIn
                            ? Icons.timer_outlined
                            : Icons.location_on_outlined,
                        color: isCheckedOut
                            ? const Color(0xFF6C63FF)
                            : isCheckedIn
                            ? const Color(0xFF00C853)
                            : const Color(0xFF283593),
                        size: 32,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24.0),

                // Status timeline or times
                if (isCheckedIn)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20.0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildTimeStat(
                            'In Time',
                            checkInTime!,
                            Icons.login,
                            Colors.green,
                          ),
                          if (isCheckedOut) ...[
                            Container(
                              height: 24,
                              width: 1,
                              color: Colors.grey.shade300,
                            ),
                            _buildTimeStat(
                              'Out Time',
                              checkOutTime!,
                              Icons.logout,
                              Colors.purple,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                if (_isLoading)
                  const SizedBox(
                    height: 50,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  SlideActionBtn(
                    isEnabled: !isCheckedOut,
                    isCheckedIn: isCheckedIn,
                    onSlide: () {
                      if (!isCheckedIn) {
                        _handleAttendance('Check-in');
                      } else if (!isCheckedOut) {
                        _handleAttendance('Check-out');
                      }
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimeStat(String label, String time, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              time,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// Simple Slide Action Button Wrapper for layout (Replacing the complex slide logic for brevity/stability)
class SlideActionBtn extends StatelessWidget {
  final bool isEnabled;
  final bool isCheckedIn;
  final VoidCallback onSlide;

  const SlideActionBtn({
    super.key,
    required this.isEnabled,
    required this.isCheckedIn,
    required this.onSlide,
  });

  @override
  Widget build(BuildContext context) {
    if (!isEnabled) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            'Attendance Completed',
            style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onSlide,
        style: ElevatedButton.styleFrom(
          backgroundColor: isCheckedIn ? Colors.purple : Color(0xFF1E90FF),
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 4,
        ),
        child: Text(
          isCheckedIn ? 'Tap to Check Out' : 'Tap to Check In',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
