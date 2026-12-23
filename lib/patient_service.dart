import 'package:cloud_functions/cloud_functions.dart';

import 'dart:convert';
import 'dart:typed_data';

class PatientService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );
  static Future<Uint8List?> getPatientProfilePhoto({
    required String patientId,
  }) async {
    final callable = _functions.httpsCallable(
      'getPatientProfilePhoto',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
    );

    final result = await callable.call({'patientId': patientId});

    final data = Map<String, dynamic>.from(result.data as Map);

    final photoBase64 = data['photoBase64'];

    if (photoBase64 == null) {
      return null;
    }

    if (photoBase64 is! String ||
        photoBase64.isEmpty ||
        photoBase64.length > 6990508) {
      throw const FormatException('Invalid patient photo response.');
    }

    final bytes = base64Decode(photoBase64);

    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw const FormatException('Invalid patient photo size.');
    }

    return bytes;
  }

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
