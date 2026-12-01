import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'caregiver_session.dart';
import 'patient_info_screen.dart';

enum SessionDestination { welcome, patientOnboarding, home }

class SessionService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  static void clearSession() {
    CaregiverSession.clear();
    PatientInfoDraft.clear();
  }

  static Future<void> logout() async {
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
    final userDoc = await _db
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.server));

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

    // 3. Verify caregiver or family membership
    if (accountRole == 'caregiver') {
      final assignmentDoc = await patientRef
          .collection('caregiverAssignments')
          .doc(uid)
          .get(const GetOptions(source: Source.server));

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

      sessionRole = 'primary';
    } else {
      final familyDoc = await patientRef
          .collection('familyMembers')
          .doc(uid)
          .get(const GetOptions(source: Source.server));

      if (!familyDoc.exists) {
        throw Exception('family-membership-not-found');
      }

      final familyData = familyDoc.data()!;

      if (familyData['isActive'] != true || familyData['userId'] != uid) {
        throw Exception('inactive-family-member');
      }

      sessionRole = 'family';
    }

    // 4. Verify patient profile
    final patientDoc = await patientRef.get(
      const GetOptions(source: Source.server),
    );

    if (!patientDoc.exists) {
      throw Exception('patient-not-found');
    }

    final patientData = patientDoc.data()!;

    if (patientData['isActive'] != true) {
      throw Exception('inactive-patient');
    }

    if (accountRole == 'caregiver' &&
        patientData['primaryCaregiverUid'] != uid) {
      throw Exception('invalid-patient-owner');
    }

    // 5. Verify authentication before saving session
    if (_auth.currentUser?.uid != uid) {
      throw Exception('authentication-failed');
    }

    // 6. Populate verified session
    CaregiverSession.caregiverId = uid;

    CaregiverSession.caregiverName =
        userData['fullName']?.toString() ??
        firebaseUser.displayName ??
        'Caregiver';

    CaregiverSession.caregiverEmail =
        userData['email']?.toString() ?? firebaseUser.email ?? '';

    CaregiverSession.caregiverRole = sessionRole;
    CaregiverSession.patientId = patientId;
    CaregiverSession.patientData = patientData;

    return SessionDestination.home;
  }
}
