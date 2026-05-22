import 'package:flutter/material.dart';

class NotificationsBanner extends StatefulWidget {
  const NotificationsBanner({super.key});

  @override
  State<NotificationsBanner> createState() => _NotificationsBannerState();
}

class _NotificationsBannerState extends State<NotificationsBanner> {
  bool isVisible = true;

  @override
  Widget build(BuildContext context) {
    if (!isVisible) return SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
      child: Container(
        decoration: BoxDecoration(
          color: Color(0xFFFFF3CD),
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(
            color: Color(0xFFFFE66D),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
          child: Row(
            children: [
              Icon(
                Icons.notifications_active,
                color: Color(0xFFFFC107),
                size: 20,
              ),
              SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Class Update',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF856404),
                      ),
                    ),
                    Text(
                      'CS301 moved to Room 305 today',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF856404),
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() {
                    isVisible = false;
                  });
                },
                child: Icon(
                  Icons.close,
                  color: Color(0xFF856404),
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
