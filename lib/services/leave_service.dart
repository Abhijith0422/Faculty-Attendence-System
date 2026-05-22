import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:faculty_assistance_system/models/leave_request_model.dart';
import 'package:faculty_assistance_system/models/faculty_user_model.dart';
import 'package:firebase_auth/firebase_auth.dart';

class LeaveService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Apply for Leave
  Future<void> applyLeave(LeaveRequest request) async {
    try {
      await _firestore.collection('leaves').add(request.toMap());
    } catch (e) {
      throw Exception('Failed to apply for leave: $e');
    }
  }

  // Fetch Current User's Leaves
  Stream<List<LeaveRequest>> getMyLeaves() {
    String uid = _auth.currentUser!.uid;
    return _firestore
        .collection('leaves')
        .where('userId', isEqualTo: uid)
        .orderBy('appliedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => LeaveRequest.fromFirestore(doc))
              .toList(),
        );
  }

  // Fetch Available Faculty for Substitution (same college only)
  Future<List<FacultyUser>> getAvailableFaculty() async {
    final String uid = _auth.currentUser!.uid;

    // Step 1: Get current user's collegeId
    final currentUserDoc = await _firestore.collection('users').doc(uid).get();
    final userData = currentUserDoc.data();
    final currentCollegeId = userData?['collegeId'] as String?;

    // Step 2: Query faculty from the same college
    QuerySnapshot snapshot;
    if (currentCollegeId != null) {
      snapshot = await _firestore
          .collection('users')
          .where('role', isEqualTo: 'faculty')
          .where('collegeId', isEqualTo: currentCollegeId)
          .get();
    } else {
      // Fallback: no college set, show all faculty (graceful degradation)
      snapshot = await _firestore
          .collection('users')
          .where('role', isEqualTo: 'faculty')
          .get();
    }

    return snapshot.docs
        .map((doc) => FacultyUser.fromFirestore(doc))
        .where((user) => user.id != uid) // Exclude self
        .toList();
  }

  // Fetch Pending Substitution Requests for Current User
  Stream<List<LeaveRequest>> getSubstitutionRequests() {
    String uid = _auth.currentUser!.uid;
    return _firestore
        .collection('leaves')
        .where('substituteId', isEqualTo: uid)
        .where('substituteStatus', isEqualTo: 'pending')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => LeaveRequest.fromFirestore(doc))
              .toList(),
        );
  }

  // Respond to Substitution Request
  Future<void> respondToSubstitution(String requestId, bool accepted) async {
    try {
      await _firestore.collection('leaves').doc(requestId).update({
        'substituteStatus': accepted ? 'accepted' : 'rejected',
      });
    } catch (e) {
      throw Exception('Failed to respond to request: $e');
    }
  }

  // Get Current User's Leave Balance
  Future<Map<String, int>> getLeaveBalance() async {
    String uid = _auth.currentUser!.uid;
    DocumentSnapshot doc = await _firestore.collection('users').doc(uid).get();

    if (doc.exists) {
      FacultyUser user = FacultyUser.fromFirestore(doc);
      return user.leaveBalance;
    }
    return {'CL': 0, 'OD': 0, 'Medical': 0};
  }
}
