import 'package:cloud_firestore/cloud_firestore.dart';

import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';

import 'familiar_person_photo_picker.dart';

import 'dart:typed_data';

class FamiliarPeopleService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static CollectionReference<Map<String, dynamic>> _peopleCollection(
    String patientId,
  ) {
    if (patientId.trim().isEmpty || patientId.contains('/')) {
      throw ArgumentError('Invalid patient ID.');
    }

    return _firestore
        .collection('patients')
        .doc(patientId)
        .collection('familiarPersons');
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> watchPeople(
    String patientId,
  ) {
    return _peopleCollection(patientId)
        .where('isActive', isEqualTo: true)
        .snapshots(includeMetadataChanges: true);
  }

  static bool isServerConfirmed(QuerySnapshot<Map<String, dynamic>> snapshot) {
    return !snapshot.metadata.isFromCache &&
        !snapshot.metadata.hasPendingWrites;
  }

  static String generatePersonId(String patientId) {
    return _peopleCollection(patientId).doc().id;
  }

  static Future<Map<String, dynamic>> createFamiliarPerson({
    required String patientId,
    required String personId,
    required String fullName,
    required String relationshipType,
    required String gender,
    required String memoryCue,
    required List<FamiliarPersonPhoto> photos,
    required bool photoConsentAttested,
  }) async {
    final photoError = FamiliarPersonPhotoPicker.validatePhotoCount(
      photos.length,
    );

    if (photoError != null) {
      throw ArgumentError(photoError);
    }

    if (!photoConsentAttested) {
      throw ArgumentError('Photo storage consent is required.');
    }

    final callable = _functions.httpsCallable(
      'createFamiliarPerson',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 210)),
    );

    final result = await callable.call({
      'patientId': patientId,
      'personId': personId,
      'fullName': fullName.trim(),
      'relationshipType': relationshipType.trim(),
      'gender': gender.toLowerCase().trim(),
      'memoryCue': memoryCue.trim(),
      'photoConsentAttested': photoConsentAttested,
      'photoBase64List': photos
          .map((photo) => base64Encode(photo.bytes))
          .toList(),
    });

    final data = Map<String, dynamic>.from(result.data as Map);

    if (data['success'] != true || data['personId'] != personId) {
      throw StateError('Invalid familiar person creation response.');
    }

    return data;
  }

  static Future<Uint8List?> getFamiliarPersonPhoto({
    required String patientId,
    required String personId,
    int photoIndex = 0,
  }) async {
    final callable = _functions.httpsCallable(
      'getFamiliarPersonPhoto',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
    );

    final result = await callable.call({
      'patientId': patientId,
      'personId': personId,
      'photoIndex': photoIndex,
    });

    final data = Map<String, dynamic>.from(result.data as Map);
    final photoBase64 = data['photoBase64'];

    if (photoBase64 == null) {
      return null;
    }

    if (photoBase64 is! String ||
        photoBase64.isEmpty ||
        photoBase64.length > 6990508) {
      throw const FormatException('Invalid familiar person photo.');
    }

    final bytes = base64Decode(photoBase64);

    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw const FormatException('Invalid image size.');
    }

    return bytes;
  }

  static Future<Map<String, dynamic>> updateFamiliarPerson({
    required String patientId,
    required String personId,
    required String fullName,
    required String relationshipType,
    required String gender,
    required String memoryCue,
    required int expectedRevision,
    List<FamiliarPersonPhoto>? replacementPhotos,
    bool photoConsentAttested = false,
  }) async {
    if (replacementPhotos != null) {
      final photoError = FamiliarPersonPhotoPicker.validatePhotoCount(
        replacementPhotos.length,
      );

      if (photoError != null) {
        throw ArgumentError(photoError);
      }

      if (!photoConsentAttested) {
        throw ArgumentError('Photo storage consent is required.');
      }
    }

    final callable = _functions.httpsCallable(
      'updateFamiliarPerson',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 210)),
    );

    final result = await callable.call({
      'patientId': patientId,
      'personId': personId,
      'fullName': fullName.trim(),
      'relationshipType': relationshipType.trim(),
      'gender': gender.toLowerCase().trim(),
      'memoryCue': memoryCue.trim(),
      'expectedRevision': expectedRevision,
      if (replacementPhotos != null) ...{
        'photoBase64List': replacementPhotos
            .map((photo) => base64Encode(photo.bytes))
            .toList(),
        'photoConsentAttested': photoConsentAttested,
      },
    });

    final data = Map<String, dynamic>.from(result.data as Map);

    if (data['success'] != true ||
        data['personId'] != personId ||
        data['revision'] != expectedRevision + 1) {
      throw StateError('Invalid familiar person update response.');
    }

    return data;
  }

  static Future<bool> removeFamiliarPerson({
    required String patientId,
    required String personId,
    required int expectedRevision,
  }) async {
    final callable = _functions.httpsCallable(
      'removeFamiliarPerson',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 150)),
    );

    final result = await callable.call({
      'patientId': patientId,
      'personId': personId,
      'expectedRevision': expectedRevision,
    });

    final data = Map<String, dynamic>.from(result.data as Map);

    if (data['success'] != true ||
        data['revision'] != expectedRevision + 1 ||
        data['cleanupComplete'] is! bool) {
      throw StateError('Invalid removal response.');
    }

    return data['cleanupComplete'] as bool;
  }
}
