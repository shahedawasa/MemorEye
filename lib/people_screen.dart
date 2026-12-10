import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'familiar_people_service.dart';
import 'caregiver_session.dart';

import 'dart:io';

import 'package:image_picker/image_picker.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  bool get _canViewPeople => CaregiverSession.canViewPeople;

  bool get _canManagePeople =>
      _canViewPeople && CaregiverSession.isPrimaryCaregiver;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _peopleStream;

  String? _streamPatientId;
  String? _streamUserId;

  final nameController = TextEditingController();
  final relationshipController = TextEditingController();
  final descriptionController = TextEditingController();
  final memoryController = TextEditingController();

  String? newPersonPhoto;
  String? selectedGender;
  @override
  void initState() {
    super.initState();
    _initializePeopleStream();
  }

  void _initializePeopleStream() {
    final patientId = CaregiverSession.patientId;
    final userId = FirebaseAuth.instance.currentUser?.uid;

    _peopleStream = null;
    _streamPatientId = null;
    _streamUserId = null;

    if (!_canViewPeople ||
        patientId == null ||
        patientId.trim().isEmpty ||
        patientId.contains('/') ||
        userId == null ||
        userId != CaregiverSession.caregiverId) {
      return;
    }

    _streamPatientId = patientId;
    _streamUserId = userId;

    _peopleStream = FamiliarPeopleService.watchPeople(patientId);
  }

  bool get _isPeopleSessionValid {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return _canViewPeople &&
        _peopleStream != null &&
        _streamPatientId != null &&
        _streamUserId != null &&
        currentUserId == _streamUserId &&
        CaregiverSession.caregiverId == _streamUserId &&
        CaregiverSession.patientId == _streamPatientId;
  }

  bool _canDisplayPeopleSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    return _isPeopleSessionValid &&
        FamiliarPeopleService.isServerConfirmed(snapshot);
  }

  void showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  @override
  Widget build(BuildContext context) {
    if (!_isPeopleSessionValid) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: purple),
                  SizedBox(height: 16),
                  Text(
                    'Access denied',
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'You do not have permission to view familiar people.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: subtitle, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _peopleStream,
      builder: (context, snapshot) {
        if (!_isPeopleSessionValid) {
          return _buildPeopleState(
            title: 'Access denied',
            message: 'You do not have permission to view familiar people.',
            icon: Icons.lock_outline,
          );
        }

        if (snapshot.hasError) {
          final error = snapshot.error;

          if (error is FirebaseException && error.code == 'permission-denied') {
            return _buildPeopleState(
              title: 'Access denied',
              message: 'Your access to familiar people is restricted.',
              icon: Icons.lock_outline,
            );
          }

          return _buildPeopleState(
            title: 'Unable to load familiar people',
            message: 'Please check your connection and try again.',
            icon: Icons.error_outline,
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting ||
            !snapshot.hasData) {
          return _buildPeopleState(
            title: 'Loading familiar people',
            message: 'Retrieving information from the server.',
            isLoading: true,
          );
        }

        if (!_canDisplayPeopleSnapshot(snapshot.data!)) {
          return _buildPeopleState(
            title: 'Waiting for server connection',
            message: 'Familiar people will be displayed once the server confirms the data.',
            icon: Icons.cloud_off_outlined,
          );
        }

        final people = _mapPeopleDocuments(snapshot.data!);

        return _buildPeopleContent(context, people);
      },
    );
  }

  String _readString(dynamic value) {
    return value is String ? value.trim() : '';
  }

  String _getInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();

    if (parts.isEmpty) {
      return '?';
    }

    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }

    return (parts.first.characters.first + parts.last.characters.first)
        .toUpperCase();
  }

  List<Map<String, String>> _mapPeopleDocuments(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (!_canDisplayPeopleSnapshot(snapshot)) {
      return [];
    }

    return snapshot.docs.where((doc) => doc.data()['isActive'] == true).map((
      doc,
    ) {
      final data = doc.data();

      final name = _readString(data['fullName']);
      final gender = _readString(data['gender']).toLowerCase();

      final enrollmentStatus = _readString(data['enrollmentStatus']);

      return <String, String>{
        'id': doc.id,
        'name': name.isEmpty ? 'Name unavailable' : name,
        'initials': _getInitials(name),
        'relationship': _readString(data['relationshipType']),
        'gender': gender == 'male'
            ? 'Male'
            : gender == 'female'
            ? 'Female'
            : '',
        'memory': _readString(data['memoryCue']),
        'enrollmentStatus':
            ['pending', 'ready', 'failed'].contains(enrollmentStatus)
            ? enrollmentStatus
            : 'unknown',
      };
    }).toList();
  }

  Widget _buildPeopleState({
    required String title,
    required String message,
    IconData? icon,
    bool isLoading = false,
  }) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading)
                const CircularProgressIndicator(color: purple)
              else
                Icon(icon ?? Icons.info_outline, color: purple, size: 48),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: darkPurple,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: subtitle, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeopleContent(
    BuildContext context,
    List<Map<String, String>> people,
  ) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'People & memories',
                        style: TextStyle(
                          color: darkPurple,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        "Help ${CaregiverSession.patientData?['fullName'] ?? 'the patient'} recognize familiar faces",
                        style: TextStyle(color: subtitle, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (_isPeopleSessionValid && _canManagePeople)
                  InkWell(
                    onTap: () => showAddPersonSheet(),
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: purple,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.add,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 17),

            // Familiar faces information card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: lavender,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.favorite_border,
                      color: purple,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Familiar faces make a difference',
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Add familiar people and their memories to prepare them for face recognition.',
                          style: TextStyle(
                            color: subtitle,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // People heading
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "${people.length} people in ${CaregiverSession.patientData?['fullName'] ?? 'the patient'}'s circle",
                  style: const TextStyle(
                    color: darkPurple,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (_isPeopleSessionValid && _canManagePeople)
                  TextButton(
                    onPressed: () => showAddPersonSheet(),
                    child: const Text(
                      'Add person',
                      style: TextStyle(
                        color: purple,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 5),

            // People cards
            ...people.map((person) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _personCard(
                  context,
                  personId: person['id']!,
                  people: people,
                  name: person['name']!,
                  initials: person['initials']!,
                  relationship: person['relationship']!,
                  description: person['gender'] ?? person['description'] ?? '',
                  memory: person['memory']!,
                ),
              );
            }),

            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Future<void> showAddPersonSheet() async {
    if (!mounted) return;

    if (!_isPeopleSessionValid || !_canManagePeople) {
      showMessage(context, 'Access denied.');
      return;
    }

    nameController.clear();
    relationshipController.clear();
    memoryController.clear();

    final formKey = GlobalKey<FormState>();
    String? photoPath;
    selectedGender = null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.91,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 12),

                      // Sheet handle
                      Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0D7ED),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),

                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(13, 17, 13, 8),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.arrow_back, color: purple),
                            ),
                            const Expanded(
                              child: Text(
                                'Add new person',
                                style: TextStyle(
                                  color: darkPurple,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close, color: subtitle),
                            ),
                          ],
                        ),
                      ),

                      Expanded(
                        child: Form(
                          key: formKey,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(13, 5, 13, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Photo
                                Center(
                                  child: Column(
                                    children: [
                                      GestureDetector(
                                        onTap: () async {
                                          if (!mounted || !context.mounted) {
                                            return;
                                          }

                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          final picker = ImagePicker();
                                          final image = await picker.pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 80,
                                            maxWidth: 1000,
                                          );

                                          if (!mounted || !context.mounted) {
                                            return;
                                          }

                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          if (image != null) {
                                            setSheetState(() {
                                              photoPath = image.path;
                                            });
                                          }
                                        },
                                        child: Container(
                                          width: 90,
                                          height: 90,
                                          decoration: const BoxDecoration(
                                            color: lavender,
                                            shape: BoxShape.circle,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: photoPath == null
                                              ? const Icon(
                                                  Icons.add,
                                                  color: purple,
                                                  size: 30,
                                                )
                                              : Image.file(
                                                  File(photoPath!),
                                                  fit: BoxFit.cover,
                                                ),
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      GestureDetector(
                                        onTap: () async {
                                          if (!mounted || !context.mounted) {
                                            return;
                                          }
                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          final picker = ImagePicker();
                                          final image = await picker.pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 80,
                                            maxWidth: 1000,
                                          );

                                          if (!mounted || !context.mounted) {
                                            return;
                                          }

                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          if (image != null) {
                                            setSheetState(() {
                                              photoPath = image.path;
                                            });
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: lavender,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.camera_alt_outlined,
                                                color: purple,
                                                size: 14,
                                              ),
                                              SizedBox(width: 5),
                                              Text(
                                                'Add photo',
                                                style: TextStyle(
                                                  color: purple,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 18),

                                _addPersonLabel('Name'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: nameController,
                                  hint: 'e.g. Margaret Mitchell',
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter the person\'s name.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 14),

                                _addPersonLabel('Relationship'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: relationshipController,
                                  hint: 'e.g. Wife, Doctor, Caregiver',
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter the relationship.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 14),

                                _addPersonLabel('Gender'),
                                const SizedBox(height: 7),

                                DropdownButtonFormField<String>(
                                  initialValue: selectedGender,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    hintText: 'Select gender',
                                    hintStyle: const TextStyle(
                                      color: subtitle,
                                      fontSize: 12,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.person_outline,
                                      color: purple,
                                      size: 20,
                                    ),
                                    filled: true,
                                    fillColor: Colors.white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(13),
                                      borderSide: const BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(13),
                                      borderSide: const BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(13),
                                      borderSide: const BorderSide(
                                        color: purple,
                                        width: 1.4,
                                      ),
                                    ),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'Male',
                                      child: Text('Male'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'Female',
                                      child: Text('Female'),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    setSheetState(() {
                                      selectedGender = value;
                                    });
                                  },
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please select gender.';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 14),

                                _addPersonLabel('Memory or story'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: memoryController,
                                  hint: 'A familiar story to share',
                                  maxLines: 3,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter a memory or story.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 18),

                                // Save button
                                SizedBox(
                                  width: double.infinity,
                                  height: 51,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      if (!mounted || !context.mounted) {
                                        return;
                                      }

                                      if (!_isPeopleSessionValid ||
                                          !_canManagePeople) {
                                        showMessage(context, 'Access denied.');
                                        return;
                                      }

                                      if (!formKey.currentState!.validate()) {
                                        return;
                                      }

                                      showMessage(
                                        context,
                                        'Saving familiar people is not available yet.',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: purple,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(15),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.check, size: 19),
                                        SizedBox(width: 7),
                                        Text(
                                          'Save person',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> showEditPersonSheet(
    String personId,
    List<Map<String, String>> people,
  ) async {
    if (!mounted) {
      return;
    }

    if (!_isPeopleSessionValid || !_canManagePeople) {
      showMessage(context, 'Access denied.');
      return;
    }

    final matches = people.where((person) => person['id'] == personId);

    if (matches.isEmpty) {
      showMessage(context, 'This person is no longer available.');
      return;
    }

    final person = matches.first;

    nameController.text = person['name'] ?? '';
    relationshipController.text = person['relationship'] ?? '';
    memoryController.text = person['memory'] ?? '';

    final gender = person['gender'];

    selectedGender = gender == 'Male' || gender == 'Female' ? gender : null;
    String? photoPath = person['photo'];

    final formKey = GlobalKey<FormState>();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.91,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 12),

                      Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0D7ED),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(13, 17, 13, 8),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.arrow_back, color: purple),
                            ),
                            const Expanded(
                              child: Text(
                                'Edit person',
                                style: TextStyle(
                                  color: darkPurple,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close, color: subtitle),
                            ),
                          ],
                        ),
                      ),

                      Expanded(
                        child: Form(
                          key: formKey,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(13, 5, 13, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Person photo
                                Center(
                                  child: Column(
                                    children: [
                                      GestureDetector(
                                        onTap: () async {
                                          if (!mounted || !context.mounted) {
                                            return;
                                          }
                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          final picker = ImagePicker();
                                          final image = await picker.pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 80,
                                            maxWidth: 1000,
                                          );

                                          if (!mounted || !context.mounted) {
                                            return;
                                          }
                                          if (!_isPeopleSessionValid ||
                                              !_canManagePeople) {
                                            showMessage(
                                              context,
                                              'Access denied.',
                                            );
                                            return;
                                          }

                                          if (image != null) {
                                            setSheetState(() {
                                              photoPath = image.path;
                                            });
                                          }
                                        },
                                        child: Container(
                                          width: 90,
                                          height: 90,
                                          clipBehavior: Clip.antiAlias,
                                          decoration: const BoxDecoration(
                                            color: lavender,
                                            shape: BoxShape.circle,
                                          ),
                                          child:
                                              photoPath != null &&
                                                  photoPath!.isNotEmpty
                                              ? Image.file(
                                                  File(photoPath!),
                                                  fit: BoxFit.cover,
                                                )
                                              : Center(
                                                  child: Text(
                                                    person['initials'] ?? '',
                                                    style: const TextStyle(
                                                      color: purple,
                                                      fontSize: 22,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 12),

                                _addPersonLabel('Name'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: nameController,
                                  hint: 'Enter name',
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter the name.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 14),

                                _addPersonLabel('Relationship'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: relationshipController,
                                  hint: 'Enter relationship',
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter the relationship.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 14),

                                _addPersonLabel('Gender'),
                                const SizedBox(height: 7),
                                DropdownButtonFormField<String>(
                                  initialValue: selectedGender,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    hintText: 'Select gender',
                                    hintStyle: const TextStyle(
                                      color: subtitle,
                                      fontSize: 12,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.person_outline,
                                      color: purple,
                                      size: 20,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(13),
                                      borderSide: const BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(13),
                                      borderSide: const BorderSide(
                                        color: borderColor,
                                      ),
                                    ),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'Male',
                                      child: Text('Male'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'Female',
                                      child: Text('Female'),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    setSheetState(() {
                                      selectedGender = value;
                                    });
                                  },
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please select gender.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 14),

                                _addPersonLabel('Memory or story'),
                                const SizedBox(height: 7),
                                _addPersonField(
                                  controller: memoryController,
                                  hint: 'A familiar story to share',
                                  maxLines: 3,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter a memory or story.';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 18),

                                // Save changes
                                SizedBox(
                                  width: double.infinity,
                                  height: 51,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      if (!mounted || !context.mounted) {
                                        return;
                                      }

                                      if (!_isPeopleSessionValid ||
                                          !_canManagePeople) {
                                        showMessage(context, 'Access denied.');
                                        return;
                                      }

                                      if (!formKey.currentState!.validate()) {
                                        return;
                                      }

                                      showMessage(
                                        context,
                                        'Updating familiar people is not available yet.',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: purple,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(15),
                                      ),
                                    ),
                                    child: const Text(
                                      '✓  Save person',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 12),

                                // Delete person
                                SizedBox(
                                  width: double.infinity,
                                  child: Center(
                                    child: TextButton.icon(
                                      onPressed: () {
                                        if (!mounted || !context.mounted) {
                                          return;
                                        }
                                        if (!_isPeopleSessionValid ||
                                            !_canManagePeople) {
                                          showMessage(
                                            context,
                                            'Access denied.',
                                          );
                                          return;
                                        }

                                        showMessage(
                                          context,
                                          'Deleting familiar people is not available yet.',
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: purple,
                                      ),
                                      label: const Text(
                                        'Delete person',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: purple,
                                        alignment: Alignment.center,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _addPersonLabel(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: darkPurple,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _addPersonField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      validator: validator,
      style: const TextStyle(color: darkPurple, fontSize: 13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: subtitle, fontSize: 12),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: purple, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: Colors.red),
        ),
      ),
    );
  }

  Widget _personCard(
    BuildContext context, {
    required String personId,
    required List<Map<String, String>> people,
    required String name,
    required String initials,
    required String relationship,
    required String description,
    required String memory,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 53,
            height: 53,
            decoration: const BoxDecoration(
              color: lavender,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: const TextStyle(
                color: purple,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: darkPurple,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (_isPeopleSessionValid && _canManagePeople)
                      InkWell(
                        onTap: () => showEditPersonSheet(personId, people),
                        child: const Icon(
                          Icons.edit_outlined,
                          color: subtitle,
                          size: 18,
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 3),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: lavender,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    relationship,
                    style: const TextStyle(
                      color: purple,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: subtitle,
                    fontSize: 10,
                    height: 1.3,
                  ),
                ),

                const SizedBox(height: 7),

                Row(
                  children: [
                    const Icon(
                      Icons.menu_book_outlined,
                      color: purple,
                      size: 13,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        memory,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: purple,
                          fontSize: 9,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    relationshipController.dispose();
    memoryController.dispose();
    super.dispose();
  }
}
