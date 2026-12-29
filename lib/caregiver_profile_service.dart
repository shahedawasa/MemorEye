import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'caregiver_session.dart';

class CaregiverProfilePhoto {
  final String? path;
  final Uint8List? bytes;

  const CaregiverProfilePhoto({required this.path, required this.bytes});
}

class CaregiverProfileService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static void _verifySession(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        CaregiverSession.caregiverId != uid) {
      throw StateError('Session is no longer valid.');
    }
  }

  static Future<Map<String, dynamic>> _call({
    required String uid,
    required String functionName,
    Map<String, dynamic> data = const {},
  }) async {
    _verifySession(uid);

    final callable = _functions.httpsCallable(
      functionName,
      options: HttpsCallableOptions(timeout: const Duration(seconds: 210)),
    );

    final result = await callable.call(data);

    _verifySession(uid);

    if (result.data is! Map) {
      throw StateError('Invalid server response.');
    }

    final response = Map<String, dynamic>.from(result.data as Map);

    if (response['success'] != true) {
      throw StateError('Profile operation failed.');
    }

    if (response.containsKey('uid') && response['uid'] != uid) {
      throw StateError('Account mismatch.');
    }

    return response;
  }

  static Future<Map<String, dynamic>> getProfile({required String uid}) {
    return _call(uid: uid, functionName: 'getMyCaregiverProfile');
  }

  static Future<Map<String, dynamic>> updateProfile({
    required String uid,
    required Map<String, dynamic> fields,
  }) {
    return _call(
      uid: uid,
      functionName: 'updateMyCaregiverProfile',
      data: fields,
    );
  }

  static Future<CaregiverProfilePhoto> getPhoto({required String uid}) async {
    final result = await _call(uid: uid, functionName: 'getMyCaregiverPhoto');

    final path = result['profilePhotoPath'];
    final encoded = result['photoBase64'];

    if (path == null && encoded == null) {
      return const CaregiverProfilePhoto(path: null, bytes: null);
    }

    if (path is! String ||
        path.isEmpty ||
        encoded is! String ||
        encoded.isEmpty) {
      throw StateError('Invalid photo response.');
    }

    return CaregiverProfilePhoto(path: path, bytes: base64Decode(encoded));
  }

  static Future<Map<String, dynamic>> replacePhoto({
    required String uid,
    required Uint8List photoBytes,
    required String? expectedPhotoPath,
  }) {
    return _call(
      uid: uid,
      functionName: 'replaceMyCaregiverPhoto',
      data: {
        'photoBase64': base64Encode(photoBytes),
        'expectedPhotoPath': expectedPhotoPath,
      },
    );
  }

  static Future<Map<String, dynamic>> removePhoto({
    required String uid,
    required String? expectedPhotoPath,
  }) {
    return _call(
      uid: uid,
      functionName: 'removeMyCaregiverPhoto',
      data: {'expectedPhotoPath': expectedPhotoPath},
    );
  }
}
