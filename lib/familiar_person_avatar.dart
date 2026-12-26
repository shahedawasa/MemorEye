import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'familiar_people_service.dart';

class FamiliarPersonAvatar extends StatefulWidget {
  final String? patientId;
  final String? sessionUid;
  final String personId;
  final String photoVersion;
  final String initials;
  final bool allowed;
  final int photoIndex;
  final double size;

  const FamiliarPersonAvatar({
    super.key,
    required this.patientId,
    required this.sessionUid,
    required this.personId,
    required this.photoVersion,
    required this.initials,
    required this.allowed,
    this.photoIndex = 0,
    this.size = 53,
  });

  @override
  State<FamiliarPersonAvatar> createState() => _FamiliarPersonAvatarState();
}

class _FamiliarPersonAvatarState extends State<FamiliarPersonAvatar> {
  late final Stream<User?> _authChanges = FirebaseAuth.instance
      .authStateChanges();

  Widget get _placeholder => Center(
    child: Text(
      widget.initials,
      style: const TextStyle(
        color: Color(0xFF6546A6),
        fontSize: 16,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Color(0xFFF0EAF9),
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
              widget.photoVersion.isEmpty) {
            return _placeholder;
          }

          return _FamiliarPhotoContent(
            key: ValueKey(
              '$uid:$patientId:${widget.personId}:${widget.photoVersion}:${widget.photoIndex}',
            ),
            patientId: patientId,
            personId: widget.personId,
            photoIndex: widget.photoIndex,
            uid: uid,
            placeholder: _placeholder,
          );
        },
      ),
    );
  }
}

class _FamiliarPhotoContent extends StatefulWidget {
  final String patientId;
  final String personId;
  final String uid;
  final Widget placeholder;
  final int photoIndex;

  const _FamiliarPhotoContent({
    super.key,
    required this.patientId,
    required this.personId,
    required this.uid,
    required this.placeholder,
    required this.photoIndex,
  });

  @override
  State<_FamiliarPhotoContent> createState() => _FamiliarPhotoContentState();
}

class _FamiliarPhotoContentState extends State<_FamiliarPhotoContent> {
  late final Future<Uint8List?> _photoFuture =
      FamiliarPeopleService.getFamiliarPersonPhoto(
        patientId: widget.patientId,
        personId: widget.personId,
        photoIndex: widget.photoIndex,
      );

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
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: false,
          errorBuilder: (context, error, stackTrace) {
            return widget.placeholder;
          },
        );
      },
    );
  }
}
