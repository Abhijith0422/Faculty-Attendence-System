import 'package:cloud_firestore/cloud_firestore.dart';

class LeaveRequest {
  final String id;
  final String userId;
  final String userName;
  final String leaveType; // 'CL', 'OD', 'Medical'
  final DateTime fromDate;
  final DateTime toDate;
  final String reason;
  final String status; // 'pending', 'approved', 'rejected'
  final String? substituteId;
  final String? substituteName;
  final String substituteStatus; // 'pending', 'accepted', 'rejected'
  final DateTime appliedAt;

  LeaveRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.leaveType,
    required this.fromDate,
    required this.toDate,
    required this.reason,
    required this.status,
    this.substituteId,
    this.substituteName,
    required this.substituteStatus,
    required this.appliedAt,
  });

  factory LeaveRequest.fromFirestore(DocumentSnapshot doc) {
    Map data = doc.data() as Map<String, dynamic>;
    return LeaveRequest(
      id: doc.id,
      userId: data['userId'] ?? '',
      userName: data['userName'] ?? '',
      leaveType: data['leaveType'] ?? 'CL',
      fromDate: (data['fromDate'] as Timestamp).toDate(),
      toDate: (data['toDate'] as Timestamp).toDate(),
      reason: data['reason'] ?? '',
      status: data['status'] ?? 'pending',
      substituteId: data['substituteId'],
      substituteName: data['substituteName'],
      substituteStatus: data['substituteStatus'] ?? 'pending',
      appliedAt: (data['appliedAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'leaveType': leaveType,
      'fromDate': Timestamp.fromDate(fromDate),
      'toDate': Timestamp.fromDate(toDate),
      'reason': reason,
      'status': status,
      'substituteId': substituteId,
      'substituteName': substituteName,
      'substituteStatus': substituteStatus,
      'appliedAt': Timestamp.fromDate(appliedAt),
    };
  }
}
