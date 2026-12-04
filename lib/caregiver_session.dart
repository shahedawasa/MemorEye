class CaregiverSession {
  static String? caregiverId;
  static String? caregiverName;
  static String? caregiverEmail;
  static String? caregiverRole;

  static String? patientId;
  static Map<String, dynamic>? patientData;

  static Map<String, bool> permissions = {};

  static bool get isPrimaryCaregiver => caregiverRole == 'primary';

  static bool get isFamilyMember => caregiverRole == 'family';

  static bool hasPermission(String permission) {
    if (caregiverId == null || patientId == null) {
      return false;
    }

    if (isPrimaryCaregiver) {
      return true;
    }

    if (!isFamilyMember) {
      return false;
    }

    return permissions[permission] == true;
  }

  static bool get canViewPatientProfile => hasPermission('viewPatientProfile');

  static bool get canViewPatientInfo => hasPermission('viewPatientInfo');

  static bool get canViewPeople => hasPermission('viewPeople');

  static bool get canViewLocation => hasPermission('viewLocation');

  static bool get canViewAlerts => hasPermission('viewAlerts');

  static bool get canSendVoiceNotes => hasPermission('voiceNotes');

  static bool get canSendEmergency => hasPermission('sendEmergency');

  static bool get canEditPatientProfile => hasPermission('editPatientProfile');

  static bool get canManageDevice => hasPermission('manageDevice');

  static bool get canManageFamily => hasPermission('manageFamily');

  static void clear() {
    caregiverId = null;
    caregiverName = null;
    caregiverEmail = null;
    caregiverRole = null;
    patientId = null;
    patientData = null;
    permissions = {};
  }
}
