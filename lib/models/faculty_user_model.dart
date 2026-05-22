import 'package:cloud_firestore/cloud_firestore.dart';

class FacultyUser {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? collegeId;
  final Map<String, int> leaveBalance;

  FacultyUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.collegeId,
    required this.leaveBalance,
  });

  factory FacultyUser.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return FacultyUser(
      id: doc.id,
      name: data['employeeName'] ?? data['name'] ?? '',
      email: data['email'] ?? '',
      role: data['role'] ?? 'faculty',
      collegeId: data['collegeId'],
      leaveBalance: Map<String, int>.from(
        data['leaveBalance'] ?? {'CL': 12, 'OD': 10, 'Medical': 10},
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'role': role,
      'collegeId': collegeId,
      'leaveBalance': leaveBalance,
    };
  }
}
