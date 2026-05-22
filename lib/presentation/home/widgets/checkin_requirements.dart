import 'package:flutter/material.dart';

class CheckinRequirementsIndicator extends StatelessWidget {
  const CheckinRequirementsIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final requirements = [
      {'icon': Icons.gps_fixed, 'label': 'GPS On', 'status': true},
      {'icon': Icons.location_on, 'label': 'Inside Campus', 'status': true},
      {'icon': Icons.face, 'label': 'Face Verification', 'status': false},
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(
            color: Colors.grey.shade200,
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
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Check-in Requirements',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF012E6F),
                ),
              ),
              SizedBox(height: 10.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(
                  requirements.length,
                  (index) {
                    final req = requirements[index];
                    final status = req['status'] as bool;
                    final icon = req['icon'] as IconData;
                    final label = req['label'] as String;

                    return Column(
                      children: [
                        Container(
                          height: 36,
                          width: 36,
                          decoration: BoxDecoration(
                            color: status
                                ? Colors.green.withOpacity(0.2)
                                : Colors.orange.withOpacity(0.2),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: status ? Colors.green : Colors.orange,
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              status
                                  ? Icons.check_circle
                                  : Icons.pending_actions,
                              color: status ? Colors.green : Colors.orange,
                              size: 18,
                            ),
                          ),
                        ),
                        SizedBox(height: 6.0),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: status ? Colors.green : Colors.orange,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
