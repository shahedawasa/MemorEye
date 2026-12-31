import 'package:flutter/material.dart';

import 'patient_info_screen.dart';
import 'notifications_screen.dart';
import 'voice_notes_screen.dart';
import 'location_screen.dart';
import 'settings_screen.dart';
import 'people_screen.dart';
import 'caregiver_info_screen.dart';
import 'patient_photo_avatar.dart';
import 'push_notification_service.dart';

import 'package:firebase_auth/firebase_auth.dart';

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

  static const red = Color(0xFFC85A65);
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      PushNotificationService.start();
    });
  }

  int selectedIndex = 0;
  late final String? _notificationsUid = session.CaregiverSession.caregiverId;

  late final String? _notificationsPatientId =
      session.CaregiverSession.patientId;

  late final Stream<User?> _notificationAuthStream = FirebaseAuth.instance
      .authStateChanges();

  late final Stream<List<NotificationItem>?>? _homeNotificationsStream =
      _createNotificationStream();

  bool get _hasNotificationAccess {
    final uid = _notificationsUid;
    final patientId = _notificationsPatientId;

    return uid != null &&
        patientId != null &&
        NotificationService.sessionValid(uid: uid, patientId: patientId);
  }

  Stream<List<NotificationItem>?>? _createNotificationStream() {
    final uid = _notificationsUid;
    final patientId = _notificationsPatientId;

    if (uid == null || patientId == null || !_hasNotificationAccess) {
      return null;
    }

    return NotificationService.watchNotifications(
      uid: uid,
      patientId: patientId,
    );
  }

  bool _canAccessTab(int index) {
    final hasSession =
        session.CaregiverSession.caregiverId != null &&
        session.CaregiverSession.patientId != null &&
        (session.CaregiverSession.isPrimaryCaregiver ||
            session.CaregiverSession.isFamilyMember);

    if (!hasSession) {
      return false;
    }

    switch (index) {
      case 0:
        return true;

      case 1:
        return session.CaregiverSession.canViewPeople;

      case 2:
        return session.CaregiverSession.canViewLocation;

      case 3:
        return session.CaregiverSession.canSendVoiceNotes;

      case 4:
        return true;

      default:
        return false;
    }
  }

  void _selectTab(int index) {
    if (!_canAccessTab(index)) {
      showMessage('You do not have permission to access this screen.');
      return;
    }

    if (selectedIndex == index) {
      return;
    }

    setState(() {
      selectedIndex = index;
    });
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  void openNotifications() {
    if (!session.CaregiverSession.canViewAlerts) {
      showMessage('You do not have permission to view alerts.');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  void _openProtectedScreen({required bool allowed, required Widget screen}) {
    if (!allowed) {
      showMessage('You do not have permission to access this screen.');
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<NotificationItem>?>(
      stream: _homeNotificationsStream,
      builder: (context, notificationsSnapshot) {
        return StreamBuilder<User?>(
          stream: _notificationAuthStream,
          initialData: FirebaseAuth.instance.currentUser,
          builder: (context, authSnapshot) {
            final canViewNotifications =
                !authSnapshot.hasError &&
                authSnapshot.data?.uid == _notificationsUid &&
                _hasNotificationAccess;

            final notifications =
                canViewNotifications && !notificationsSnapshot.hasError
                ? notificationsSnapshot.data
                : null;

            return _buildHome(context, notifications, canViewNotifications);
          },
        );
      },
    );
  }

  Widget _buildHome(
    BuildContext context,
    List<NotificationItem>? notifications,
    bool canViewNotifications,
  ) {
    final unreadCount =
        notifications?.where((item) => !item.isRead).length ?? 0;

    final isPrimary = session.CaregiverSession.caregiverRole == 'primary';
    final hasQuickAccess =
        isPrimary ||
        session.CaregiverSession.isFamilyMember ||
        session.CaregiverSession.canSendVoiceNotes ||
        session.CaregiverSession.canViewLocation ||
        session.CaregiverSession.canViewAlerts ||
        session.CaregiverSession.canViewPatientInfo;
    final activeIndex = _canAccessTab(selectedIndex) ? selectedIndex : 0;

    if (activeIndex != selectedIndex) {
      final previousIndex = selectedIndex;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        if (selectedIndex == previousIndex && !_canAccessTab(selectedIndex)) {
          setState(() {
            selectedIndex = 0;
          });
        }
      });
    }
    if (!_canAccessTab(0)) {
      return const Scaffold(body: Center(child: Text('Session unavailable.')));
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: activeIndex == 4
          ? SettingsScreen(onHomePressed: () => _selectTab(0))
          : activeIndex == 1
          ? const PeopleScreen()
          : activeIndex == 2
          ? const LocationScreen()
          : activeIndex == 3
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
                        if (canViewNotifications) ...[
                          const SizedBox(width: 8),
                          Badge(
                            isLabelVisible: unreadCount > 0,
                            backgroundColor: red,
                            label: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                            ),
                            child: _notificationButton(),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Patient card
                    if (session.CaregiverSession.canViewPatientProfile) ...[
                      GestureDetector(
                        onTap: session.CaregiverSession.canViewPatientInfo
                            ? () {
                                if (!session
                                    .CaregiverSession
                                    .canViewPatientInfo) {
                                  return;
                                }

                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const PatientInfoScreen(),
                                  ),
                                );
                              }
                            : null,
                        child: _patientCard(),
                      ),
                      const SizedBox(height: 25),
                    ],

                    if (hasQuickAccess) ...[
                      const Text(
                        'Quick access',
                        style: TextStyle(
                          color: darkPurple,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 15),

                      if (session.CaregiverSession.canSendVoiceNotes) ...[
                        _voiceNotesButton(),
                        const SizedBox(height: 14),
                      ],

                      _quickAccessSection(),

                      const SizedBox(height: 15),
                    ],
                    // Emergency assistance
                    if (session.CaregiverSession.canSendEmergency) ...[
                      _emergencyButton(),
                      const SizedBox(height: 28),
                    ],

                    if (canViewNotifications) ...[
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
                            onPressed: openNotifications,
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
                      _recentActivity(notifications),
                    ],

                    const SizedBox(height: 15),
                  ],
                ),
              ),
            ),

      bottomNavigationBar: _bottomNavigation(activeIndex),
    );
  }

  Widget _recentActivity(List<NotificationItem>? notifications) {
    final items = notifications?.take(3).toList();

    if (items == null || items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 27,
              backgroundColor: lavender,
              child: Icon(Icons.notifications_none, color: purple, size: 27),
            ),
            const SizedBox(height: 12),
            Text(
              items == null ? 'Activity unavailable' : 'No recent activity',
              style: const TextStyle(
                color: darkPurple,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              items == null
                  ? 'Waiting for verified server updates.'
                  : 'New patient notifications will appear here.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: subtitle, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return Column(
      children: items.map((item) {
        final IconData icon = switch (item.type) {
          'glasses_removed' => Icons.visibility_off_outlined,
          'glasses_worn' => Icons.visibility_outlined,
          'stranger_detected' => Icons.person_search_outlined,
          'emergency_requested' => Icons.emergency_outlined,
          _ => Icons.notifications_outlined,
        };

        final Color color =
            item.severity == 'warning' || item.severity == 'critical'
            ? red
            : item.type == 'glasses_worn'
            ? const Color(0xFF4A8A61)
            : purple;

        return Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: InkWell(
            onTap: openNotifications,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: color, size: 23),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: darkPurple,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.description,
                          style: const TextStyle(color: subtitle, fontSize: 11),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.createdAt == null
                              ? 'Time unavailable'
                              : DateFormat('dd/MM/yyyy • HH:mm')
                                    .format(item.createdAt!.toLocal()),
                          style: const TextStyle(color: subtitle, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  if (!item.isRead)
                    const Icon(Icons.circle, color: purple, size: 8),
                  const SizedBox(width: 7),
                  const Icon(Icons.chevron_right, color: subtitle, size: 20),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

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
        child: const Icon(
          Icons.notifications_none,
          color: darkPurple,
          size: 23,
        ),
      ),
    );
  }

  Widget _patientCard() {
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
          Row(
            children: [
              PatientPhotoAvatar(
                patientId: session.CaregiverSession.patientId,
                sessionUid: session.CaregiverSession.caregiverId,
                allowed: session.CaregiverSession.canViewPatientProfile,
                size: 58,
                backgroundColor: lavender,
                iconColor: purple,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR PATIENT',
                      style: TextStyle(
                        color: subtitle,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      session.CaregiverSession.patientData?['fullName'] ??
                          'Patient',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Row(
                      children: [
                        Icon(Icons.circle, color: subtitle, size: 8),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Device status unavailable',
                            style: TextStyle(color: subtitle, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (session.CaregiverSession.canViewPatientInfo) ...[
                const SizedBox(width: 5),
                const Icon(Icons.chevron_right, color: subtitle, size: 23),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: lavender,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: purple,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Safety status unknown',
                        style: TextStyle(
                          color: darkPurple,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Live monitoring is not available yet.',
                        style: TextStyle(color: subtitle, fontSize: 9),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.info_outline, color: subtitle, size: 22),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Caregiver voice notes
  Widget _voiceNotesButton() {
    return InkWell(
      onTap: () => _selectTab(3),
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

  Widget _quickAccessSection() {
    final cards = <Widget>[
      if (session.CaregiverSession.isPrimaryCaregiver ||
          session.CaregiverSession.isFamilyMember)
        _quickAccessCard(
          icon: Icons.person_outline,
          title: 'My Profile',
          onTap: () => _openProtectedScreen(
            allowed:
                session.CaregiverSession.isPrimaryCaregiver ||
                session.CaregiverSession.isFamilyMember,
            screen: const CaregiverInfoScreen(),
          ),
        ),
    ];

    if (cards.isEmpty) {
      return const SizedBox.shrink();
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      mainAxisExtent: 94,
      children: cards,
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
        if (!session.CaregiverSession.canSendEmergency) {
          showMessage('You do not have permission to send emergency alerts.');
          return;
        }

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
              'This is a demonstration. No real emergency alert will be sent.',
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
                  if (!session.CaregiverSession.canSendEmergency) {
                    Navigator.pop(context);
                    showMessage(
                      'You do not have permission to send emergency alerts.',
                    );
                    return;
                  }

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
                    'Demo only - alert delivery unavailable',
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

  Widget _bottomNavigation(int activeIndex) {
    final items = <(int, IconData, String)>[
      if (_canAccessTab(0)) (0, Icons.home_outlined, 'Home'),

      if (_canAccessTab(1)) (1, Icons.people_outline, 'People'),

      if (_canAccessTab(2)) (2, Icons.location_on_outlined, 'Location'),

      if (_canAccessTab(3)) (3, Icons.volume_up_outlined, 'Voice Notes'),

      if (_canAccessTab(4)) (4, Icons.settings_outlined, 'Settings'),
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
              final selected = activeIndex == routeIndex;

              return Expanded(
                child: InkWell(
                  onTap: () => _selectTab(routeIndex),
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
