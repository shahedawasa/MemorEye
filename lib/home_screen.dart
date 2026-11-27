import 'package:flutter/material.dart';

import 'patient_info_screen.dart';
import 'notifications_screen.dart';
import 'voice_notes_screen.dart';
import 'location_screen.dart';
import 'settings_screen.dart';
import 'people_screen.dart';
import 'caregiver_info_screen.dart';
import 'notification_service.dart';
import 'caregiver_session.dart' as session;

import 'package:intl/intl.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const green = Color(0xFF4A8A61);
  static const lightGreen = Color(0xFFEAF5ED);
  static const red = Color(0xFFC85A65);

  int selectedIndex = 0;

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  void openNotifications() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const NotificationsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPrimary = session.CaregiverSession.caregiverRole == 'primary';

    return Scaffold(
      backgroundColor: Colors.white,
      body: selectedIndex == 4
          ? SettingsScreen(
              onHomePressed: () {
                setState(() {
                  selectedIndex = 0;
                });
              },
            )
          : selectedIndex == 1
          ? const PeopleScreen()
          : selectedIndex == 2
          ? const LocationScreen()
          : selectedIndex == 3 && isPrimary
          ? const VoiceNotesScreen()
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Date and greeting
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                DateFormat('EEEE, MMMM d')
                                    .format(DateTime.now())
                                    .toUpperCase(),
                                style: const TextStyle(
                                  color: purple,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.3,
                                ),
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Good morning, ${session.CaregiverSession.caregiverName ?? 'Caregiver'}',
                                maxLines: 1,
                                style: TextStyle(
                                  color: darkPurple,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _notificationButton(),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Patient card
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const PatientInfoScreen(),
                          ),
                        );
                      },
                      child: _patientCard(),
                    ),

                    const SizedBox(height: 25),

                    // Quick access title
                    const Text(
                      'Quick access',
                      style: TextStyle(
                        color: darkPurple,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 15),

                    // Voice notes - Primary Caregiver only
                    if (isPrimary) ...[
                      _voiceNotesButton(),
                      const SizedBox(height: 14),
                    ],

                    // First row
                    Row(
                      children: [
                        Expanded(
                          child: _quickAccessCard(
                            icon: Icons.location_on_outlined,
                            title: 'Location',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const LocationScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _quickAccessCard(
                            icon: Icons.person_outline,
                            title: 'Caregiver Info',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const CaregiverInfoScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Second row
                    Row(
                      children: [
                        Expanded(
                          child: _quickAccessCard(
                            icon: Icons.notifications_none,
                            title: 'Alerts',
                            onTap: openNotifications,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _quickAccessCard(
                            icon: Icons.description_outlined,
                            title: 'Patient info',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const PatientInfoScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 15),

                    // Emergency assistance
                    _emergencyButton(),

                    const SizedBox(height: 28),

                    // Recent activity header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent activity',
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const NotificationsScreen(),
                              ),
                            );
                          },
                          child: const Text(
                            'See all',
                            style: TextStyle(
                              color: purple,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Empty Recent activity box
                    ValueListenableBuilder<int>(
                      valueListenable: NotificationService.notificationUpdates,
                      builder: (context, updateCount, child) {
                        final recentNotifications = NotificationService
                            .notifications
                            .take(2)
                            .toList();

                        if (recentNotifications.isEmpty) {
                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 25,
                              horizontal: 15,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(
                                color: borderColor,
                                width: 1.2,
                              ),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: const Column(
                              children: [
                                CircleAvatar(
                                  radius: 27,
                                  backgroundColor: lavender,
                                  child: Icon(
                                    Icons.notifications_none,
                                    color: purple,
                                    size: 27,
                                  ),
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'No recent activity',
                                  style: TextStyle(
                                    color: darkPurple,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Your recent activities will appear here.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: subtitle,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        return Column(
                          children: recentNotifications.map((item) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 9),
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.1,
                                ),
                                borderRadius: BorderRadius.circular(19),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: item['background'],
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Icon(
                                      item['icon'],
                                      color: item['color'],
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['title'],
                                          style: const TextStyle(
                                            color: darkPurple,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          item['description'],
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: subtitle,
                                            fontSize: 10,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          item['time'],
                                          style: const TextStyle(
                                            color: subtitle,
                                            fontSize: 9,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),

                    const SizedBox(height: 15),
                  ],
                ),
              ),
            ),

      bottomNavigationBar: _bottomNavigation(),
    );
  }

  // Notification button
  Widget _notificationButton() {
    return InkWell(
      onTap: openNotifications,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: 1.3),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.notifications_none, color: darkPurple, size: 23),
            Positioned(
              top: 9,
              right: 10,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: purple,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Patient information card
  Widget _patientCard() {
    return ValueListenableBuilder<bool>(
      valueListenable: NotificationService.isInsideSafeZone,
      builder: (context, isSafe, child) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: borderColor, width: 1.2),
            borderRadius: BorderRadius.circular(23),
          ),
          child: Column(
            children: [
              // Patient information
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: const BoxDecoration(
                      color: lavender,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.person, color: purple, size: 35),
                  ),

                  const SizedBox(width: 13),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'YOUR PATIENT',
                          style: TextStyle(
                            color: subtitle,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          session.CaregiverSession.patientData?['fullName'] ??
                              'Patient',

                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(Icons.circle, color: green, size: 8),
                            SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Safe & connected',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: subtitle, fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 5),

                  const Icon(Icons.chevron_right, color: subtitle, size: 23),
                ],
              ),

              const SizedBox(height: 16),

              // Safety status
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSafe ? lightGreen : const Color(0xFFFCEBEC),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isSafe
                            ? const Color(0xFFD9EFE0)
                            : const Color(0xFFF8DADD),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isSafe
                            ? Icons.shield_outlined
                            : Icons.warning_amber_rounded,
                        color: isSafe ? green : const Color(0xFFC85A65),
                        size: 21,
                      ),
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSafe
                                ? '${session.CaregiverSession.patientData?['fullName'] ?? 'Patient'} is safe'
                                : '${session.CaregiverSession.patientData?['fullName'] ?? 'Patient'} is outside the safe zone',
                            style: TextStyle(
                              color: isSafe
                                  ? const Color(0xFF397B52)
                                  : const Color(0xFFC85A65),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Last checked 6 minutes ago',
                            style: TextStyle(color: green, fontSize: 9),
                          ),
                        ],
                      ),
                    ),

                    Icon(
                      isSafe ? Icons.check_circle_outline : Icons.error_outline,
                      color: isSafe ? green : const Color(0xFFC85A65),
                      size: 22,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Caregiver voice notes
  Widget _voiceNotesButton() {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const VoiceNotesScreen()),
        );
      },
      borderRadius: BorderRadius.circular(19),
      child: Container(
        width: double.infinity,
        height: 52,
        decoration: BoxDecoration(
          color: purple,
          borderRadius: BorderRadius.circular(19),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.volume_up_outlined, color: Colors.white, size: 21),
            SizedBox(width: 10),
            Text(
              'Caregiver Voice Notes',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickAccessCard({
    required IconData icon,
    required String title,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap:
          onTap ??
          () {
            showMessage('$title screen will be added later.');
          },
      borderRadius: BorderRadius.circular(19),
      child: Container(
        height: 94,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: borderColor, width: 1.2),
          borderRadius: BorderRadius.circular(19),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: lavender,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: purple, size: 21),
            ),

            Text(
              title,
              style: const TextStyle(
                color: darkPurple,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Emergency assistance
  Widget _emergencyButton() {
    return InkWell(
      onTap: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Emergency Alert',
              style: TextStyle(color: darkPurple, fontWeight: FontWeight.bold),
            ),
            content: const Text(
              'Are you sure you want to send an emergency alert to your care circle?',
              style: TextStyle(color: subtitle, fontSize: 14),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('Cancel', style: TextStyle(color: subtitle)),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  showMessage('Demo only: Emergency alert has not been sent.');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Confirm'),
              ),
            ],
          ),
        );
      },
      borderRadius: BorderRadius.circular(19),
      child: Container(
        width: double.infinity,
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: red,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.bolt, color: red, size: 25),
            ),

            const SizedBox(width: 11),

            const Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Emergency assistance',
                    maxLines: 1,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Send an alert to your care circle',
                    maxLines: 1,
                    style: TextStyle(color: Colors.white, fontSize: 9),
                  ),
                ],
              ),
            ),

            const Icon(Icons.chevron_right, color: Colors.white, size: 23),
          ],
        ),
      ),
    );
  }

  // Bottom navigation

  Widget _bottomNavigation() {
    final isPrimary = session.CaregiverSession.caregiverRole == 'primary';

    final items = <(int, IconData, String)>[
      (0, Icons.home_outlined, 'Home'),
      (1, Icons.people_outline, 'People'),
      (2, Icons.location_on_outlined, 'Location'),
      if (isPrimary) (3, Icons.volume_up_outlined, 'Voice Notes'),
      (4, Icons.settings_outlined, 'Settings'),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: borderColor, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 59,
          child: Row(
            children: List.generate(items.length, (index) {
              final routeIndex = items[index].$1;
              final selected = selectedIndex == routeIndex;

              return Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      selectedIndex = routeIndex;
                    });
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        items[index].$2,
                        color: selected ? purple : subtitle,
                        size: 21,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        items[index].$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected ? purple : subtitle,
                          fontSize: 8,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: selected ? purple : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
