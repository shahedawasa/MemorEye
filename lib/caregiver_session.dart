class CaregiverSession {
  static String? caregiverId;
  static String? caregiverName;
  static String? caregiverEmail;
  static String? caregiverRole;

  static String? patientId;
  static Map<String, dynamic>? patientData;

  static void clear() {
    caregiverId = null;
    caregiverName = null;
    caregiverEmail = null;
    caregiverRole = null;
    patientId = null;
    patientData = null;
  }
}
