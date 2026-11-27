import 'package:flutter/material.dart';

import 'caregiver_session.dart';

class NotificationService {
  static final ValueNotifier<bool> isInsideSafeZone = ValueNotifier<bool>(true);
  static final ValueNotifier<int> notificationUpdates = ValueNotifier<int>(0);
  static final List<Map<String, dynamic>> notifications = [
    {
      'title': 'Unknown face detected',
      'description':
          'A person was seen near ${CaregiverSession.patientData?['fullName'] ?? 'the patient'} at Oak Street Park.',
      'time': '10 min ago',
      'icon': Icons.error_outline,
      'unread': true,
      'color': const Color(0xFF6546A6),
      'background': const Color(0xFFF0EAF9),
    },
    {
      'title': 'Location updated',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'}'s current location is Oak Street Park.",
      'time': '32 min ago',
      'icon': Icons.location_on_outlined,
      'unread': true,
      'color': const Color(0xFF6546A6),
      'background': const Color(0xFFF0EAF9),
    },
    {
      'title': 'Battery is running low',
      'description': 'Smart glasses battery is at 24%.',
      'time': '1 hr ago',
      'icon': Icons.battery_3_bar,
      'unread': false,
      'color': const Color(0xFF6546A6),
      'background': const Color(0xFFF0EAF9),
    },
    {
      'title': 'Daily check-in complete',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'} answered the morning check-in.",
      'time': '2 hrs ago',
      'icon': Icons.check_circle_outline,
      'unread': false,
      'color': const Color(0xFF4A8A61),
      'background': Color(0xFFEAF5ED),
    },
    {
      'title': 'Device reconnected',
      'description': 'MemorEye glasses are connected again.',
      'time': 'Yesterday',
      'icon': Icons.bluetooth,
      'unread': false,
      'color': Color(0xFF6546A6),
      'background': Color(0xFFF0EAF9),
    },
  ];

  static void addSafeZoneAlert({
    required bool isInsideSafeZone,
    required DateTime time,
  }) {
    notifications.insert(0, {
      'title': isInsideSafeZone ? 'Returned Safely' : 'Safe Zone Alert',
      'description': isInsideSafeZone
          ? "${CaregiverSession.patientData?['fullName'] ?? 'The patient'} has returned to the safe zone."
          : "${CaregiverSession.patientData?['fullName'] ?? 'The patient'} has left the safe zone.",
      'time': _formatTime(time),
      'icon': isInsideSafeZone
          ? Icons.check_circle_outline
          : Icons.warning_amber_rounded,
      'unread': true,
      'color': isInsideSafeZone
          ? const Color(0xFF4A8A61)
          : const Color(0xFFC85A65),
      'background': isInsideSafeZone
          ? const Color(0xFFEAF5ED)
          : const Color(0xFFFCEBEC),
    });
    notificationUpdates.value++;
  }

  static String _formatTime(DateTime time) {
    final hour = time.hour;
    final displayHour = hour > 12
        ? hour - 12
        : hour == 0
        ? 12
        : hour;

    return '$displayHour:${time.minute.toString().padLeft(2, '0')} '
        '${hour >= 12 ? 'PM' : 'AM'}';
  }
}
