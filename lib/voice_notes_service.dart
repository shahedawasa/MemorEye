import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'caregiver_session.dart';

class VoiceNotesService {
  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static void _verifySession(String uid, String patientId) {
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        CaregiverSession.caregiverId != uid ||
        CaregiverSession.patientId != patientId ||
        !CaregiverSession.canSendVoiceNotes) {
      throw StateError('Voice notes access denied.');
    }
  }

  static Future<Map<String, dynamic>> _call({
    required String uid,
    required String patientId,
    required String functionName,
    required Map<String, dynamic> data,
  }) async {
    _verifySession(uid, patientId);

    final callable = _functions.httpsCallable(
      functionName,
      options: HttpsCallableOptions(timeout: const Duration(seconds: 210)),
    );

    final result = await callable.call({
      ...data,
      'patientId': patientId,
      'expectedUid': uid,
    });

    _verifySession(uid, patientId);

    if (result.data is! Map) {
      throw StateError('Invalid server response.');
    }

    final response = Map<String, dynamic>.from(result.data as Map);

    if (response['success'] != true) {
      throw StateError('Voice note operation failed.');
    }

    return response;
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> watchNotes({
    required String uid,
    required String patientId,
  }) {
    _verifySession(uid, patientId);

    return _db
        .collection('patients')
        .doc(patientId)
        .collection('voiceNotes')
        .where('isActive', isEqualTo: true)
        .snapshots(includeMetadataChanges: true);
  }

  static Future<Map<String, dynamic>> createTextNote({
    required String uid,
    required String patientId,
    required String text,
    required String language,
  }) {
    return _call(
      uid: uid,
      patientId: patientId,
      functionName: 'createVoiceNote',
      data: {'type': 'text', 'text': text.trim(), 'language': language},
    );
  }

  static Future<Map<String, dynamic>> createRecording({
    required String uid,
    required String patientId,
    required Uint8List audioBytes,
  }) {
    return _call(
      uid: uid,
      patientId: patientId,
      functionName: 'createVoiceNote',
      data: {'type': 'recording', 'audioBase64': base64Encode(audioBytes)},
    );
  }

  static Future<Uint8List> getRecording({
    required String uid,
    required String patientId,
    required String noteId,
  }) async {
    final response = await _call(
      uid: uid,
      patientId: patientId,
      functionName: 'getVoiceNoteAudio',
      data: {'noteId': noteId},
    );

    final encoded = response['audioBase64'];

    if (response['noteId'] != noteId ||
        response['contentType'] != 'audio/wav' ||
        encoded is! String ||
        encoded.isEmpty) {
      throw StateError('Invalid recording response.');
    }

    return base64Decode(encoded);
  }

  static Future<Map<String, dynamic>> removeNote({
    required String uid,
    required String patientId,
    required String noteId,
  }) {
    return _call(
      uid: uid,
      patientId: patientId,
      functionName: 'removeVoiceNote',
      data: {'noteId': noteId},
    );
  }
}
