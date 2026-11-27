import 'package:flutter/material.dart';

import 'notification_service.dart';
import 'caregiver_session.dart';

class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key});

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const green = Color(0xFF4A8A61);

  int zoomLevel = 0;
  DateTime lastUpdated = DateTime.now();
  bool isLocationUpdating = false;
  bool isInsideSafeZone = true;
  bool isSimulatingMovement = false;
  final List<Map<String, String>> locationHistory = [
    {
      'time': '10:42 AM',
      'place': 'Oak Street Park',
      'description': 'Arrived on walking route',
    },
    {
      'time': '9:56 AM',
      'place':
          "${CaregiverSession.patientData?['fullName'] ?? 'Patient'}'s home",
      'description': 'Left safe zone',
    },
    {
      'time': '9:15 AM',
      'place':
          "${CaregiverSession.patientData?['fullName'] ?? 'Patient'}'s home",
      'description': 'Location recorded',
    },
  ];

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  void toggleSafeZone() {
    setState(() {
      isInsideSafeZone = !isInsideSafeZone;
      NotificationService.isInsideSafeZone.value = isInsideSafeZone;
      isSimulatingMovement = !isInsideSafeZone;

      final now = DateTime.now();
      final hour = now.hour;

      final formattedTime =
          '${hour > 12
              ? hour - 12
              : hour == 0
              ? 12
              : hour}:'
          '${now.minute.toString().padLeft(2, '0')} '
          '${hour >= 12 ? 'PM' : 'AM'}';

      locationHistory.insert(0, {
        'time': formattedTime,
        'place': isInsideSafeZone ? 'Oak Street Park' : 'Outside Safe Zone',
        'description': isInsideSafeZone
            ? 'Returned to safe zone'
            : 'Left safe zone',
      });
    });
    NotificationService.addSafeZoneAlert(
      isInsideSafeZone: isInsideSafeZone,
      time: DateTime.now(),
    );
    final patientName = CaregiverSession.patientData?['fullName'] ?? 'Patient';

    showMessage(
      isInsideSafeZone
          ? '$patientName returned to the safe zone'
          : 'Warning: $patientName left the safe zone',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  // Back button
                  IconButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.arrow_back, color: purple, size: 28),
                    tooltip: 'Back to patient info',
                  ),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${CaregiverSession.patientData?['fullName'] ?? 'Patient'}'s location",
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'A calm view of where he is',
                          style: TextStyle(color: subtitle, fontSize: 15),
                        ),
                      ],
                    ),
                  ),

                  // Refresh button
                  IconButton(
                    onPressed: isLocationUpdating
                        ? null
                        : () async {
                            setState(() {
                              isLocationUpdating = true;
                            });

                            await Future.delayed(const Duration(seconds: 1));

                            if (!mounted) return;

                            setState(() {
                              lastUpdated = DateTime.now();
                              isLocationUpdating = false;

                              final hour = lastUpdated.hour;
                              final formattedTime =
                                  '${hour > 12
                                      ? hour - 12
                                      : hour == 0
                                      ? 12
                                      : hour}:'
                                  '${lastUpdated.minute.toString().padLeft(2, '0')} '
                                  '${hour >= 12 ? 'PM' : 'AM'}';

                              locationHistory.insert(0, {
                                'time': formattedTime,
                                'place': 'Oak Street Park',
                                'description': 'Location updated',
                              });
                            });

                            showMessage('Location updated');
                          },
                    icon: isLocationUpdating
                        ? const SizedBox(
                            width: 25,
                            height: 25,
                            child: CircularProgressIndicator(
                              color: purple,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Icon(Icons.sync, color: purple, size: 31),
                    tooltip: 'Refresh location',
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Map
              _mapCard(),

              const SizedBox(height: 25),

              // Location status
              Row(
                children: [
                  Icon(Icons.circle, color: green, size: 13),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isLocationUpdating
                          ? 'Updating location...'
                          : 'Location is current',
                      style: TextStyle(
                        color: darkPurple,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '${lastUpdated.hour > 12
                        ? lastUpdated.hour - 12
                        : lastUpdated.hour == 0
                        ? 12
                        : lastUpdated.hour}:'
                    '${lastUpdated.minute.toString().padLeft(2, '0')} '
                    '${lastUpdated.hour >= 12 ? 'PM' : 'AM'}',
                    style: const TextStyle(color: subtitle, fontSize: 14),
                  ),
                ],
              ),

              const SizedBox(height: 25),

              // Current address card
              _addressCard(),

              const SizedBox(height: 38),

              // History title
              const Text(
                'Location history',
                style: TextStyle(
                  color: darkPurple,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 15),

              // History card
              _historyCard(),
            ],
          ),
        ),
      ),
    );
  }

  // Map card
  Widget _mapCard() {
    return Container(
      height: 390,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFF0EDF7),
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(27),
      ),
      child: Stack(
        children: [
          // Decorative roads
          Positioned(
            left: -65,
            top: 100,
            child: Transform.rotate(
              angle: 0.38,
              child: Container(
                width: 850,
                height: 23,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),

          Positioned(
            left: -100,
            top: 215,
            child: Transform.rotate(
              angle: -0.53,
              child: Container(
                width: 850,
                height: 23,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),

          Positioned(
            right: 165,
            top: -45,
            child: Transform.rotate(
              angle: -0.3,
              child: Container(
                width: 23,
                height: 500,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ),

          // Park
          Positioned(
            top: 35,
            left: 35,
            child: Transform.rotate(
              angle: -0.2,
              child: Container(
                width: 220,
                height: 145,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFDAD2EB),
                  borderRadius: BorderRadius.circular(80),
                ),
                child: const Text(
                  'OAK STREET PARK',
                  style: TextStyle(
                    color: subtitle,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ),
          // Safe Zone circle
          // Safe Zone circle
          Positioned(
            top: 75,
            left: 0,
            right: 0,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isInsideSafeZone
                      ? green.withValues(alpha: 0.13)
                      : const Color(0xFFC85A65).withValues(alpha: 0.13),
                  border: Border.all(
                    color: isInsideSafeZone
                        ? green.withValues(alpha: 0.65)
                        : const Color(0xFFC85A65).withValues(alpha: 0.75),
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
          // Patient marker
          Positioned(
            top: isInsideSafeZone ? 115 : 245,
            left: 0,
            right: 0,
            child: Column(
              children: [
                Container(
                  width: 95,
                  height: 95,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDAD2EB),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      color: purple,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 5),
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      color: Colors.white,
                      size: 35,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${CaregiverSession.patientData?['fullName'] ?? 'Patient'} is here",
                        style: TextStyle(
                          color: darkPurple,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Updated just now',
                        style: TextStyle(color: subtitle, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Simulate movement button
          Positioned(
            left: 15,
            bottom: 20,
            child: ElevatedButton.icon(
              onPressed: toggleSafeZone,
              icon: const Icon(
                Icons.directions_walk,
                color: Colors.white,
                size: 18,
              ),
              label: const Text(
                'Simulate movement',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: purple,
                elevation: 2,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
          ),
          // Safe Zone warning
          if (!isInsideSafeZone)
            Positioned(
              top: 15,
              left: 15,
              right: 15,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCEBEC),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: const Color(0xFFC85A65),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFC85A65),
                      size: 23,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Safe Zone Alert',
                            style: TextStyle(
                              color: Color(0xFFC85A65),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            "${CaregiverSession.patientData?['fullName'] ?? 'Patient'} has left the safe zone.",
                            style: TextStyle(color: darkPurple, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // Zoom controls
          Positioned(
            right: 20,
            bottom: 20,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Column(
                children: [
                  IconButton(
                    onPressed: () {
                      setState(() {
                        zoomLevel++;
                      });
                    },
                    icon: const Icon(Icons.add, color: darkPurple),
                  ),

                  Container(width: 40, height: 1, color: borderColor),

                  IconButton(
                    onPressed: () {
                      setState(() {
                        if (zoomLevel > 0) zoomLevel--;
                      });
                    },
                    icon: const Icon(Icons.remove, color: darkPurple),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Current address card
  Widget _addressCard() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 65,
            decoration: BoxDecoration(
              color: lavender,
              borderRadius: BorderRadius.circular(19),
            ),
            child: const Icon(Icons.near_me_outlined, color: purple, size: 32),
          ),

          const SizedBox(width: 15),

          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CURRENT ADDRESS',
                  style: TextStyle(
                    color: subtitle,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),

                SizedBox(height: 8),

                Text(
                  'Oak Street Park',
                  style: TextStyle(
                    color: darkPurple,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                SizedBox(height: 5),

                Text(
                  '124 Oak Street, Amman',
                  style: TextStyle(color: subtitle, fontSize: 13),
                ),
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: isInsideSafeZone
                  ? const Color(0xFFEAF5ED)
                  : const Color(0xFFFCEBEC),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                Icon(
                  isInsideSafeZone
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                  color: isInsideSafeZone ? green : const Color(0xFFC85A65),
                  size: 17,
                ),
                const SizedBox(width: 5),
                Text(
                  isInsideSafeZone ? 'Inside Safe Zone' : 'Outside Safe Zone',
                  style: TextStyle(
                    color: isInsideSafeZone ? green : const Color(0xFFC85A65),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Location history card
  Widget _historyCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: 1.3),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Column(
        children: List.generate(locationHistory.length, (index) {
          final item = locationHistory[index];

          return Column(
            children: [
              _historyItem(
                time: item['time']!,
                place: item['place']!,
                description: item['description']!,
                active: index == 0,
              ),

              if (index != locationHistory.length - 1)
                const Divider(color: borderColor, height: 1),
            ],
          );
        }),
      ),
    );
  }

  // Individual history item
  Widget _historyItem({
    required String time,
    required String place,
    required String description,
    required bool active,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 23),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              time,
              style: const TextStyle(
                color: darkPurple,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          Icon(Icons.circle, color: active ? purple : borderColor, size: 11),

          const SizedBox(width: 17),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place,
                  style: const TextStyle(
                    color: darkPurple,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  description,
                  style: const TextStyle(color: subtitle, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
