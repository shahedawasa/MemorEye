import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'patient_service.dart';

class PatientPhotoAvatar extends StatefulWidget {
  final String? patientId;
  final String? sessionUid;
  final bool allowed;
  final double size;
  final Color backgroundColor;
  final Color iconColor;
  final IconData fallbackIcon;

  const PatientPhotoAvatar({
    super.key,
    required this.patientId,
    required this.sessionUid,
    required this.allowed,
    required this.size,
    required this.backgroundColor,
    required this.iconColor,
    this.fallbackIcon = Icons.person,
  });

  @override
  State<PatientPhotoAvatar> createState() => _PatientPhotoAvatarState();
}

class _PatientPhotoAvatarState extends State<PatientPhotoAvatar> {
  late final Stream<User?> _authChanges = FirebaseAuth.instance
      .authStateChanges();

  Widget get _placeholder =>
      Icon(widget.fallbackIcon, color: widget.iconColor, size: 35);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        shape: BoxShape.circle,
      ),
      child: StreamBuilder<User?>(
        stream: _authChanges,
        initialData: FirebaseAuth.instance.currentUser,
        builder: (context, snapshot) {
          final uid = snapshot.data?.uid;
          final patientId = widget.patientId;

          if (!widget.allowed ||
              uid == null ||
              uid != widget.sessionUid ||
              uid != FirebaseAuth.instance.currentUser?.uid ||
              patientId == null ||
              patientId.isEmpty) {
            return _placeholder;
          }

          return _PatientPhotoProfile(
            key: ValueKey('$uid:$patientId'),
            patientId: patientId,
            uid: uid,
            placeholder: _placeholder,
          );
        },
      ),
    );
  }
}

class _PatientPhotoProfile extends StatefulWidget {
  final String patientId;
  final String uid;
  final Widget placeholder;

  const _PatientPhotoProfile({
    super.key,
    required this.patientId,
    required this.uid,
    required this.placeholder,
  });

  @override
  State<_PatientPhotoProfile> createState() => _PatientPhotoProfileState();
}

class _PatientPhotoProfileState extends State<_PatientPhotoProfile> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream =
      FirebaseFirestore.instance
          .collection('patients')
          .doc(widget.patientId)
          .collection('sharedData')
          .doc('profile')
          .snapshots(includeMetadataChanges: true);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, snapshot) {
        final document = snapshot.data;

        if (FirebaseAuth.instance.currentUser?.uid != widget.uid ||
            snapshot.hasError ||
            document == null ||
            !document.exists ||
            document.metadata.isFromCache ||
            document.metadata.hasPendingWrites) {
          return widget.placeholder;
        }

        final photoPath = document.data()?['profilePhotoPath'];

        if (photoPath is! String || photoPath.isEmpty) {
          return widget.placeholder;
        }

        return _PatientPhotoContent(
          key: ValueKey('${widget.uid}:${widget.patientId}:$photoPath'),
          patientId: widget.patientId,
          uid: widget.uid,
          placeholder: widget.placeholder,
        );
      },
    );
  }
}

class _PatientPhotoContent extends StatefulWidget {
  final String patientId;
  final String uid;
  final Widget placeholder;

  const _PatientPhotoContent({
    super.key,
    required this.patientId,
    required this.uid,
    required this.placeholder,
  });

  @override
  State<_PatientPhotoContent> createState() => _PatientPhotoContentState();
}

class _PatientPhotoContentState extends State<_PatientPhotoContent> {
  late final Future<Uint8List?> _photoFuture =
      PatientService.getPatientProfilePhoto(patientId: widget.patientId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _photoFuture,
      builder: (context, snapshot) {
        if (FirebaseAuth.instance.currentUser?.uid != widget.uid ||
            snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError ||
            snapshot.data == null) {
          return widget.placeholder;
        }

        return Image.memory(
          snapshot.data!,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          gaplessPlayback: false,
          errorBuilder: (context, error, stackTrace) {
            return widget.placeholder;
          },
        );
      },
    );
  }
}
