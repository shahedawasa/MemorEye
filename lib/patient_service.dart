import 'package:cloud_functions/cloud_functions.dart';

class PatientService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static Future<Map<String, dynamic>> updatePatientProfile({
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String address,
    required String alzheimerStage,
    required String preferredLanguage,
    required String emergencyContactName,
    required String emergencyContactPhone,
    required String emergencyContactRelationship,
    String? nationality,
    String? maritalStatus,
  }) async {
    final callable = _functions.httpsCallable('updatePatientProfile');

    final result = await callable.call({
      'fullName': fullName.trim(),
      'dateOfBirth': dateOfBirth,
      'gender': gender,
      'nationality': nationality?.trim(),
      'maritalStatus': maritalStatus,
      'address': address.trim(),
      'alzheimerStage': alzheimerStage,
      'preferredLanguage': preferredLanguage,
      'emergencyContact': {
        'name': emergencyContactName.trim(),
        'phone': emergencyContactPhone.trim(),
        'relationship': emergencyContactRelationship.trim(),
      },
    });

    return Map<String, dynamic>.from(result.data as Map);
  }
}
