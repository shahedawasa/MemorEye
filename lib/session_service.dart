import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'caregiver_session.dart';
import 'push_notification_service.dart';

enum SessionDestination { welcome, patientOnboarding, home }

class SessionService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  static const _serverOptions = GetOptions(source: Source.server);

  static const _familyPermissionKeys = [
    'viewPatientProfile',
    'viewPatientInfo',
    'viewPeople',
    'viewLocation',
    'viewAlerts',
    'voiceNotes',
    'sendEmergency',
  ];
  static void clearSession() {
    CaregiverSession.clear();
  }

  static Future<void> logout() async {
    await PushNotificationService.stop();

    clearSession();

    await _auth.signOut();
  }

  static Future<SessionDestination> restoreSession() async {
    clearSession();

    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      return SessionDestination.welcome;
    }

    final uid = firebaseUser.uid;

    // 1. Verify user profile
    final userDoc = await _db.collection('users').doc(uid).get(_serverOptions);

    if (!userDoc.exists) {
      throw Exception('profile-not-found');
    }

    final userData = userDoc.data()!;

    if (userData['isActive'] != true) {
      throw Exception('inactive-user');
    }

    final accountRole = userData['role'];
    final patientId = userData['patientId'];

    if (accountRole != 'caregiver' && accountRole != 'family') {
      throw Exception('invalid-role');
    }

    if (patientId is! String ||
        patientId.trim().isEmpty ||
        patientId.contains('/')) {
      throw Exception('patient-not-linked');
    }

    // 2. Verify registration state
    if (accountRole == 'caregiver') {
      final profileCompleted = userData['profileCompleted'];

      if (profileCompleted == false) {
        if (_auth.currentUser?.uid != uid) {
          throw Exception('authentication-failed');
        }

        return SessionDestination.patientOnboarding;
      }

      if (profileCompleted != true) {
        throw Exception('invalid-registration-state');
      }
    }

    final patientRef = _db.collection('patients').doc(patientId);

    String sessionRole;

    final Map<String, bool> sessionPermissions = {};
    final Map<String, dynamic> sessionPatientData = {};

    // 3. Verify membership and load authorized data
    if (accountRole == 'caregiver') {
      final assignmentDoc = await patientRef
          .collection('caregiverAssignments')
          .doc(uid)
          .get(_serverOptions);

      if (!assignmentDoc.exists) {
        throw Exception('assignment-not-found');
      }

      final assignmentData = assignmentDoc.data()!;

      if (assignmentData['isActive'] != true ||
          assignmentData['caregiverId'] != uid) {
        throw Exception('inactive-assignment');
      }

      if (assignmentData['role'] != 'primary') {
        throw Exception('invalid-assignment-role');
      }

      // Primary caregiver can read the full patient document
      final patientDoc = await patientRef.get(_serverOptions);

      if (!patientDoc.exists) {
        throw Exception('patient-not-found');
      }

      final patientData = patientDoc.data()!;

      if (patientData['isActive'] != true) {
        throw Exception('inactive-patient');
      }

      if (patientData['primaryCaregiverUid'] != uid) {
        throw Exception('invalid-patient-owner');
      }

      sessionPatientData.addAll(patientData);
      sessionRole = 'primary';
    } else {
      // Family member verification
      final familyRef = patientRef.collection('familyMembers').doc(uid);

      final familyDoc = await familyRef.get(_serverOptions);

      if (!familyDoc.exists) {
        throw Exception('family-membership-not-found');
      }

      final familyData = familyDoc.data()!;

      if (familyData['isActive'] != true || familyData['userId'] != uid) {
        throw Exception('inactive-family-member');
      }

      final rawPermissions = familyData['permissions'];

      if (rawPermissions is! Map) {
        throw Exception('invalid-family-permissions');
      }

      // Only explicitly allowed permissions are accepted
      for (final key in _familyPermissionKeys) {
        sessionPermissions[key] = rawPermissions[key] == true;
      }

      // Administrative permissions are always denied
      sessionPermissions['editPatientProfile'] = false;
      sessionPermissions['manageDevice'] = false;
      sessionPermissions['manageFamily'] = false;

      final sharedRef = patientRef.collection('sharedData');

      // Read only authorized shared documents
      final sharedDocuments = {
        'profile': 'viewPatientProfile',
        'personalInfo': 'viewPatientInfo',
        'location': 'viewLocation',
      };

      for (final entry in sharedDocuments.entries) {
        if (sessionPermissions[entry.value] != true) {
          continue;
        }

        final sharedDoc = await sharedRef.doc(entry.key).get(_serverOptions);

        if (!sharedDoc.exists) {
          throw Exception('shared-data-not-found');
        }

        sessionPatientData.addAll(sharedDoc.data()!);
      }

      // Recheck membership after loading shared data
      final latestFamilyDoc = await familyRef.get(_serverOptions);

      final latestFamilyData = latestFamilyDoc.data();

      if (latestFamilyData == null ||
          latestFamilyData['isActive'] != true ||
          latestFamilyData['userId'] != uid) {
        throw Exception('inactive-family-member');
      }

      final latestPermissions = latestFamilyData['permissions'];

      if (latestPermissions is! Map) {
        throw Exception('invalid-family-permissions');
      }

      for (final key in _familyPermissionKeys) {
        if ((latestPermissions[key] == true) != sessionPermissions[key]) {
          throw Exception('family-permissions-changed');
        }
      }

      sessionRole = 'family';
    }

    // 4. Verify authentication before saving session
    if (_auth.currentUser?.uid != uid) {
      throw Exception('authentication-failed');
    }

    // 5. Populate verified session
    CaregiverSession.caregiverId = uid;

    CaregiverSession.caregiverName =
        userData['fullName']?.toString() ??
        firebaseUser.displayName ??
        'Caregiver';

    CaregiverSession.caregiverEmail =
        userData['email']?.toString() ?? firebaseUser.email ?? '';

    CaregiverSession.caregiverRole = sessionRole;
    CaregiverSession.patientId = patientId;
    CaregiverSession.patientData = sessionPatientData;
    CaregiverSession.permissions = sessionPermissions;

    return SessionDestination.home;
  }
}
