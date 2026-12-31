import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'caregiver_session.dart';

class PushNotificationService {
  static const _uidKey = 'push_registered_uid';
  static const _fidKey = 'push_registered_fid';

  static StreamSubscription<String>? _registrationSubscription;

  static Future<void> _pendingOperation = Future<void>.value();

  static int _generation = 0;

  static bool get _supported {
    return !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        Firebase.app().options.projectId == 'memoreye-a2047';
  }

  static bool _sessionValid(String uid) {
    return FirebaseAuth.instance.currentUser?.uid == uid &&
        CaregiverSession.caregiverId == uid &&
        CaregiverSession.canViewAlerts;
  }

  static Future<void> _queue(Future<void> Function() operation) {
    _pendingOperation = _pendingOperation.then((_) => operation()).catchError((
      Object error,
      StackTrace stack,
    ) {
      debugPrint('Push notification operation failed.');
    });

    return _pendingOperation;
  }

  static Future<void> start() {
    if (!_supported) return Future<void>.value();

    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null || !_sessionValid(uid)) {
      return Future<void>.value();
    }

    final generation = ++_generation;

    return _queue(() async {
      await _registrationSubscription?.cancel();

      if (generation != _generation || !_sessionValid(uid)) {
        return;
      }

      final messaging = FirebaseMessaging.instance;

      final permission = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (generation != _generation || !_sessionValid(uid)) {
        return;
      }

      if (permission.authorizationStatus != AuthorizationStatus.authorized) {
        debugPrint('Push notification permission not granted.');

        await _removeRegistration(uid);
        return;
      }

      _registrationSubscription = messaging.onRegistered.listen(
        (fid) {
          unawaited(
            _queue(() async {
              if (generation != _generation || !_sessionValid(uid)) {
                return;
              }

              await _registerInstallation(uid, fid);
            }),
          );
        },
        onError: (Object error) {
          debugPrint('FCM registration callback failed.');
        },
      );

      await messaging.register().timeout(const Duration(seconds: 20));
    });
  }

  static Future<void> _registerInstallation(String uid, String fid) async {
    if (!_sessionValid(uid)) return;

    final preferences = await SharedPreferences.getInstance();

    final oldUid = preferences.getString(_uidKey);
    final oldFid = preferences.getString(_fidKey);

    final functions = FirebaseFunctions.instanceFor(region: 'us-central1');

    if (oldUid != null && oldUid != uid && oldFid == fid) {
      throw StateError('Previous push installation requires cleanup.');
    }

    if (oldUid == uid && oldFid != null && oldFid != fid) {
      await functions
          .httpsCallable('unregisterPushInstallation')
          .call({'expectedUid': uid, 'fid': oldFid})
          .timeout(const Duration(seconds: 10));
    }

    if (!_sessionValid(uid)) return;

    // Retain the installation reference for logout cleanup.
    await preferences.setString(_fidKey, fid);
    await preferences.setString(_uidKey, uid);

    final result = await functions
        .httpsCallable('registerPushInstallation')
        .call({'expectedUid': uid, 'fid': fid})
        .timeout(const Duration(seconds: 10));

    if (result.data is! Map || result.data['success'] != true) {
      throw StateError('Push registration failed.');
    }

    if (!_sessionValid(uid)) return;

    debugPrint('FCM installation registered successfully.');
  }

  static Future<void> _removeRegistration(String uid) async {
    final preferences = await SharedPreferences.getInstance();

    final storedUid = preferences.getString(_uidKey);
    final fid = preferences.getString(_fidKey);

    if (storedUid == uid && fid != null) {
      try {
        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          throw StateError('Authentication session mismatch.');
        }

        await FirebaseFunctions.instanceFor(region: 'us-central1')
            .httpsCallable('unregisterPushInstallation')
            .call({'expectedUid': uid, 'fid': fid})
            .timeout(const Duration(seconds: 10));

        await preferences.remove(_fidKey);
        await preferences.remove(_uidKey);
      } catch (_) {
        debugPrint('Push server cleanup could not be confirmed.');
      }
    }

    try {
      await FirebaseMessaging.instance.unregister().timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      debugPrint('FCM unregistration could not be confirmed.');
    }
  }

  static Future<void> stop() {
    if (!_supported) return Future<void>.value();

    _generation++;

    final uid = FirebaseAuth.instance.currentUser?.uid;

    return _queue(() async {
      await _registrationSubscription?.cancel();
      _registrationSubscription = null;

      if (uid == null) return;

      await _removeRegistration(uid);
    });
  }
}
