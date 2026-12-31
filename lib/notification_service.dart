import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'caregiver_session.dart';

class NotificationItem {
  final String id;
  final String type;
  final String title;
  final String description;
  final String severity;
  final bool isRead;
  final DateTime? createdAt;

  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.severity,
    required this.isRead,
    required this.createdAt,
  });

  factory NotificationItem.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final timestamp = data['createdAt'];

    return NotificationItem(
      id: document.id,
      type: data['type']?.toString() ?? 'unknown',
      title: data['title']?.toString() ?? 'Notification',
      description: data['description']?.toString() ?? '',
      severity: data['severity']?.toString() ?? 'info',
      isRead: data['isRead'] == true,
      createdAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }
}

class NotificationService {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  static bool sessionValid({required String uid, required String patientId}) {
    return _auth.currentUser?.uid == uid &&
        CaregiverSession.caregiverId == uid &&
        CaregiverSession.patientId == patientId &&
        CaregiverSession.canViewAlerts;
  }

  static void _verifySession(String uid, String patientId) {
    if (!sessionValid(uid: uid, patientId: patientId)) {
      throw StateError('Notification access denied.');
    }
  }

  static Stream<List<NotificationItem>?> watchNotifications({
    required String uid,
    required String patientId,
  }) async* {
    _verifySession(uid, patientId);

    final snapshots = _db
        .collection('notifications')
        .where('recipientUserId', isEqualTo: uid)
        .where('patientId', isEqualTo: patientId)
        .snapshots(includeMetadataChanges: true);

    await for (final snapshot in snapshots) {
      _verifySession(uid, patientId);

      if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
        yield null;
        continue;
      }

      final items = snapshot.docs.map(NotificationItem.fromDocument).toList();

      items.sort((a, b) {
        final first = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final second = b.createdAt?.millisecondsSinceEpoch ?? 0;

        return second.compareTo(first);
      });

      yield List<NotificationItem>.unmodifiable(items);
    }
  }

  static Future<void> markRead({
    required String uid,
    required String patientId,
    required String notificationId,
  }) async {
    _verifySession(uid, patientId);

    final reference = _db.collection('notifications').doc(notificationId);

    await _db.runTransaction((transaction) async {
      _verifySession(uid, patientId);

      final snapshot = await transaction.get(reference);
      final data = snapshot.data();

      if (data == null ||
          data['recipientUserId'] != uid ||
          data['patientId'] != patientId) {
        throw StateError('Notification access denied.');
      }

      if (data['isRead'] == true) return;

      _verifySession(uid, patientId);

      transaction.update(reference, {
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    });

    _verifySession(uid, patientId);
  }
}
