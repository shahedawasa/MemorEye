import 'package:cloud_functions/cloud_functions.dart';

import 'dart:convert';
import 'dart:typed_data';

class RegistrationService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static Future<Map<String, dynamic>> registerPrimaryCaregiver({
    required String fullName,
    required String phoneE164,
    required String deviceId,
    required String activationCode,
  }) async {
    final callable = _functions.httpsCallable(
      'completePatientProfile',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 150)),
    );

    final result = await callable.call({
      'fullName': fullName.trim(),
      'phoneE164': phoneE164.trim(),
      'deviceId': deviceId.trim(),
      'activationCode': activationCode.trim(),
    });

    return Map<String, dynamic>.from(result.data as Map);
  }

  static Future<Map<String, dynamic>> registerFamilyMember({
    required String fullName,
    required String phoneE164,
    required String invitationCode,
  }) async {
    final callable = _functions.httpsCallable('registerFamilyMember');

    final result = await callable.call({
      'fullName': fullName.trim(),
      'phoneE164': phoneE164.trim(),
      'invitationCode': invitationCode.trim(),
    });

    return Map<String, dynamic>.from(result.data as Map);
  }

  static Future<Map<String, dynamic>> completePatientProfile({
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String address,
    required String alzheimerStage,
    required String preferredLanguage,
    required String relationshipToPatient,
    required String emergencyContactName,
    required String emergencyContactPhone,
    required String emergencyContactRelationship,
    String? nationality,
    String? maritalStatus,
    Uint8List? photoBytes,
  }) async {
    final callable = _functions.httpsCallable('completePatientProfile');

    final result = await callable.call({
      'fullName': fullName.trim(),
      'dateOfBirth': dateOfBirth,
      'gender': gender,
      'nationality': nationality?.trim(),
      'maritalStatus': maritalStatus,
      'address': address.trim(),
      'alzheimerStage': alzheimerStage,
      'preferredLanguage': preferredLanguage,
      'relationshipToPatient': relationshipToPatient.trim(),
      'photoBase64': photoBytes == null ? null : base64Encode(photoBytes),
      'emergencyContact': {
        'name': emergencyContactName.trim(),
        'phone': emergencyContactPhone.trim(),
        'relationship': emergencyContactRelationship.trim(),
      },
    });

    return Map<String, dynamic>.from(result.data as Map);
  }
}
