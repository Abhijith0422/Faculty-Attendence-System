import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class AttendanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> markAttendance({
    required String status, // 'Check-in' or 'Check-out'
    required double latitude,
    required double longitude,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    final String dateKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final String timestamp = DateFormat('HH:mm:ss').format(DateTime.now());

    final docRef = _firestore
        .collection('attendance')
        .doc(dateKey)
        .collection('records')
        .doc(user.uid);

    await docRef.set({
      'uid': user.uid,
      'date': dateKey,
      'name':
          user.displayName ??
          'Unknown', // Ideally fetch from profile logic if needed
      if (status == 'Check-in') 'checkInTime': timestamp,
      if (status == 'Check-in')
        'checkInLocation': GeoPoint(latitude, longitude),
      if (status == 'Check-out') 'checkOutTime': timestamp,
      if (status == 'Check-out')
        'checkOutLocation': GeoPoint(latitude, longitude),
      'status': status == 'Check-in'
          ? 'Present'
          : 'Completed', // Simplified status
      'lastUpdated': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Also update a summary in users collection if needed for quick access
    await _firestore.collection('users').doc(user.uid).update({
      'lastAttendanceStatus': status,
      'lastAttendanceTime': FieldValue.serverTimestamp(),
    });
  }

  Stream<DocumentSnapshot> getTodayAttendance() {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();

    final String dateKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return _firestore
        .collection('attendance')
        .doc(dateKey)
        .collection('records')
        .doc(user.uid)
        .snapshots();
  }
}
