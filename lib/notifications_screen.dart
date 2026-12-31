import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'caregiver_session.dart';
import 'notification_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const red = Color(0xFFC85A65);
  static const green = Color(0xFF4A8A61);

  late final String? _uid;
  late final String? _patientId;

  late final Stream<User?> _authStream;

  Stream<List<NotificationItem>?>? _notificationsStream;

  bool _updating = false;

  bool get _sessionValid =>
      _uid != null &&
      _patientId != null &&
      NotificationService.sessionValid(uid: _uid, patientId: _patientId);

  @override
  void initState() {
    super.initState();

    _uid = CaregiverSession.caregiverId;
    _patientId = CaregiverSession.patientId;

    _authStream = FirebaseAuth.instance.authStateChanges();

    if (_sessionValid) {
      _notificationsStream = NotificationService.watchNotifications(
        uid: _uid!,
        patientId: _patientId!,
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted || !_sessionValid) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  Future<void> _markAllRead(List<NotificationItem> notifications) async {
    if (_updating || !_sessionValid) return;

    setState(() => _updating = true);

    try {
      for (final item in notifications) {
        if (!mounted || !_sessionValid) return;
        if (item.isRead) continue;

        await NotificationService.markRead(
          uid: _uid!,
          patientId: _patientId!,
          notificationId: item.id,
        );
      }

      _showMessage('All displayed notifications marked as read.');
    } catch (_) {
      _showMessage(
        'Could not mark all notifications as read. '
        'Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _updating = false);
      }
    }
  }

  Future<void> _openNotification(NotificationItem item) async {
    if (_updating || !_sessionValid) return;

    if (item.isRead) {
      _showMessage(item.title);
      return;
    }

    setState(() => _updating = true);

    try {
      await NotificationService.markRead(
        uid: _uid!,
        patientId: _patientId!,
        notificationId: item.id,
      );

      _showMessage(item.title);
    } catch (_) {
      _showMessage('Could not update the notification.');
    } finally {
      if (mounted) {
        setState(() => _updating = false);
      }
    }
  }

  IconData _notificationIcon(String type) {
    switch (type) {
      case 'glasses_removed':
        return Icons.visibility_off_outlined;

      case 'glasses_worn':
        return Icons.visibility_outlined;

      case 'stranger_detected':
        return Icons.person_search_outlined;

      case 'emergency_requested':
        return Icons.emergency_outlined;

      case 'safe_zone_exit':
        return Icons.location_off_outlined;

      case 'low_battery':
        return Icons.battery_alert_outlined;

      case 'device_disconnected':
        return Icons.bluetooth_disabled;

      case 'device_reconnected':
        return Icons.bluetooth_connected;

      default:
        return Icons.notifications_outlined;
    }
  }

  Color _notificationColor(NotificationItem item) {
    if (item.severity == 'critical' || item.severity == 'warning') {
      return red;
    }

    if (item.type == 'glasses_worn' || item.type == 'device_reconnected') {
      return green;
    }

    return purple;
  }

  String _formatTime(BuildContext context, DateTime? date) {
    if (date == null) return 'Time unavailable';

    final local = date.toLocal();
    final localization = MaterialLocalizations.of(context);

    return '${localization.formatShortDate(local)} • '
        '${localization.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  Widget _notificationCard(NotificationItem item) {
    final color = _notificationColor(item);

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: InkWell(
        onTap: _updating ? null : () => _openNotification(item),
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(
              color: item.isRead ? Colors.transparent : borderColor,
              width: 1.2,
            ),
            borderRadius: BorderRadius.circular(19),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _notificationIcon(item.type),
                  color: color,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              color: darkPurple,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!item.isRead)
                          const Icon(Icons.circle, color: purple, size: 7),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.description,
                      style: const TextStyle(
                        color: subtitle,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _formatTime(context, item.createdAt),
                      style: const TextStyle(color: subtitle, fontSize: 10),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: subtitle, size: 22),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String description) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: lavender,
              child: Icon(icon, color: purple, size: 30),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                color: darkPurple,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: subtitle),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifications() {
    return StreamBuilder<List<NotificationItem>?>(
      stream: _notificationsStream,
      builder: (context, snapshot) {
        if (!_sessionValid) {
          return _emptyState(
            Icons.lock_outline,
            'Access unavailable',
            'You do not have permission to view notifications.',
          );
        }

        if (snapshot.hasError) {
          return _emptyState(
            Icons.error_outline,
            'Notifications unavailable',
            'Check your access permissions or connection.',
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: purple));
        }

        final notifications = snapshot.data;

        if (notifications == null) {
          return _emptyState(
            Icons.cloud_off_outlined,
            'Checking for updates',
            'Waiting for a verified server connection.',
          );
        }

        if (notifications.isEmpty) {
          return _emptyState(
            Icons.notifications_none,
            'No notifications yet',
            'Patient updates will appear here when available.',
          );
        }

        final unreadCount = notifications.where((item) => !item.isRead).length;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$unreadCount new updates',
                    style: const TextStyle(
                      color: darkPurple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _updating || unreadCount == 0
                      ? null
                      : () => _markAllRead(notifications),
                  child: const Text(
                    'Mark all read',
                    style: TextStyle(color: purple),
                  ),
                ),
              ],
            ),
            if (_updating) const LinearProgressIndicator(color: purple),
            const SizedBox(height: 12),
            ...notifications.map(_notificationCard),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: purple,
        elevation: 0,
        title: const Text(
          'Notifications',
          style: TextStyle(color: darkPurple, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<User?>(
          stream: _authStream,
          initialData: FirebaseAuth.instance.currentUser,
          builder: (context, snapshot) {
            if (snapshot.data?.uid != _uid || !_sessionValid) {
              return _emptyState(
                Icons.lock_outline,
                'Access unavailable',
                'You do not have permission to view notifications.',
              );
            }

            return _buildNotifications();
          },
        ),
      ),
    );
  }
}
