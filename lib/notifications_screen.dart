import 'package:flutter/material.dart';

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
  static const green = Color(0xFF4A8A61);
  List<Map<String, dynamic>> get notifications =>
      NotificationService.notifications;
  int get unreadCount =>
      notifications.where((item) => item['unread'] == true).length;

  void markAllRead() {
    setState(() {
      for (final item in notifications) {
        item['unread'] = false;
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('All notifications marked as read.'),
        backgroundColor: purple,
      ),
    );
  }

  void openNotification(int index) {
    setState(() {
      notifications[index]['unread'] = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(notifications[index]['title']),
        backgroundColor: purple,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotificationService.notificationUpdates,
      builder: (context, updateCount, child) {
        return Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 47,
                          height: 47,
                          decoration: BoxDecoration(
                            border: Border.all(color: borderColor),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.arrow_back,
                            color: purple,
                            size: 23,
                          ),
                        ),
                      ),

                      const SizedBox(width: 13),

                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notifications',
                              style: TextStyle(
                                color: darkPurple,
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Stay close to what matters',
                              style: TextStyle(color: subtitle, fontSize: 12),
                            ),
                          ],
                        ),
                      ),

                      TextButton(
                        onPressed: markAllRead,
                        child: const Text(
                          'Mark all read',
                          style: TextStyle(
                            color: purple,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Updates heading
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$unreadCount new updates',
                        style: const TextStyle(
                          color: darkPurple,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: lavender,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Today',
                          style: TextStyle(
                            color: purple,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Notification list
                  ...List.generate(
                    notifications.length,
                    (index) => _notificationCard(index),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _notificationCard(int index) {
    final item = notifications[index];
    final bool unread = item['unread'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: InkWell(
        onTap: () => openNotification(index),
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            border: unread ? Border.all(color: borderColor, width: 1.2) : null,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: item['background'],
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(item['icon'], color: item['color'], size: 23),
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
                            item['title'],
                            style: const TextStyle(
                              color: darkPurple,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),

                        if (unread)
                          const Padding(
                            padding: EdgeInsets.only(left: 5),
                            child: Icon(Icons.circle, color: purple, size: 7),
                          ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    Text(
                      item['description'],
                      style: const TextStyle(
                        color: subtitle,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      item['time'],
                      style: const TextStyle(color: subtitle, fontSize: 9),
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
}
