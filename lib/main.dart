import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:faculty_assistance_system/presentation/main_layout.dart';
import 'package:faculty_assistance_system/presentation/login/login_page.dart';
import 'package:faculty_assistance_system/presentation/login/widgets/add_employee_details.dart';
import 'package:faculty_assistance_system/presentation/login/widgets/face_enrollment_page.dart';
import 'package:faculty_assistance_system/services/notification_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

/// Must be a top-level function — called when FCM arrives while app is killed/background
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  await NotificationService().init();
  await NotificationService().showNotification(
    id: message.hashCode,
    title: message.notification?.title ?? 'Faculty Assistance',
    body: message.notification?.body ?? '',
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Initialize local notifications
  await NotificationService().init();

  // Register FCM background handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Handle FCM when app is in foreground
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final notification = message.notification;
    if (notification != null) {
      NotificationService().showNotification(
        id: message.hashCode,
        title: notification.title ?? 'Faculty Assistance',
        body: notification.body ?? '',
      );
    }
  });

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Faculty Assistance System',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          return FutureBuilder<DocumentSnapshot>(
            future: FirebaseFirestore.instance
                .collection('users')
                .doc(snapshot.data!.uid)
                .get(),
            builder: (context, userSnapshot) {
              if (userSnapshot.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }

              if (userSnapshot.hasData && userSnapshot.data!.exists) {
                final data = userSnapshot.data!.data() as Map<String, dynamic>?;
                final faceRegistered = data?['face_registered'] == true;

                if (faceRegistered) {
                  return const MainLayout();
                } else {
                  return const FaceEnrollmentPage();
                }
              } else {
                return const AddEmployeeDetailsPage();
              }
            },
          );
        }

        return LoginPage();
      },
    );
  }
}
