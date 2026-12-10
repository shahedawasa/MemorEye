import 'package:cloud_firestore/cloud_firestore.dart';

class FamiliarPeopleService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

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
    return _peopleCollection(patientId).snapshots(includeMetadataChanges: true);
  }

  static bool isServerConfirmed(QuerySnapshot<Map<String, dynamic>> snapshot) {
    return !snapshot.metadata.isFromCache &&
        !snapshot.metadata.hasPendingWrites;
  }
}
