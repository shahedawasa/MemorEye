import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'familiar_person_photo_picker.dart';
import 'familiar_people_service.dart';
import 'caregiver_session.dart';
import 'familiar_person_avatar.dart';

import 'package:cloud_functions/cloud_functions.dart';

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
      final photoPaths = data['photoPaths'];

      final photoVersion =
          data['photoStorageConsentAttested'] == true &&
              data['consentStatus'] != 'revoked' &&
              photoPaths is List &&
              photoPaths.isNotEmpty
          ? _readString(photoPaths.first)
          : '';
      final revision = data['revision'] ?? 0;

      final photoCount =
          photoVersion.isNotEmpty &&
              photoPaths is List &&
              photoPaths.length <= 3
          ? photoPaths.length
          : 0;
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
        'photoVersion': photoVersion,
        'revision': revision.toString(),
        'photoCount': photoCount.toString(),
        'consentStatus': _readString(data['consentStatus']),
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
                  photoVersion: person['photoVersion'] ?? '',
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
    final List<FamiliarPersonPhoto> selectedPhotos = [];
    bool isPickingPhotos = false;
    bool isSavingPerson = false;
    bool photoConsentAttested = false;
    bool showConsentError = false;

    final patientId = _streamPatientId!;
    final sessionUid = _streamUserId!;

    final personId = FamiliarPeopleService.generatePersonId(patientId);

    selectedGender = null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return PopScope(
              canPop: !isSavingPerson && !isPickingPhotos,
              child: AbsorbPointer(
                absorbing: isSavingPerson,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Container(
                    height: MediaQuery.of(context).size.height * 0.91,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(25),
                      ),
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
                                  icon: const Icon(
                                    Icons.arrow_back,
                                    color: purple,
                                  ),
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
                                  icon: const Icon(
                                    Icons.close,
                                    color: subtitle,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: Form(
                              key: formKey,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  13,
                                  5,
                                  13,
                                  20,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Person photos
                                    _buildPhotoSelection(
                                      context: context,
                                      setSheetState: setSheetState,
                                      selectedPhotos: selectedPhotos,
                                      isPickingPhotos: isPickingPhotos,
                                      onPickingChanged: (value) {
                                        setSheetState(() {
                                          isPickingPhotos = value;
                                        });
                                      },
                                    ),

                                    const SizedBox(height: 18),

                                    _addPersonLabel('Name'),
                                    const SizedBox(height: 7),
                                    _addPersonField(
                                      controller: nameController,
                                      hint: 'e.g. Margaret Mitchell',
                                      validator: (value) {
                                        if (value == null ||
                                            value.trim().isEmpty) {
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
                                        if (value == null ||
                                            value.trim().isEmpty) {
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
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 13,
                                              vertical: 13,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          borderSide: const BorderSide(
                                            color: borderColor,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          borderSide: const BorderSide(
                                            color: borderColor,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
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
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return 'Please enter a memory or story.';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 18),
                                    CheckboxListTile(
                                      value: photoConsentAttested,
                                      activeColor: purple,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity:
                                          ListTileControlAffinity.leading,
                                      title: const Text(
                                        'I confirm that this person has given permission '
                                        'to store their photos in MemorEye.',
                                        style: TextStyle(
                                          color: darkPurple,
                                          fontSize: 12,
                                        ),
                                      ),
                                      onChanged: isSavingPerson
                                          ? null
                                          : (value) {
                                              setSheetState(() {
                                                photoConsentAttested =
                                                    value ?? false;

                                                showConsentError = false;
                                              });
                                            },
                                    ),
                                    if (showConsentError)
                                      const Padding(
                                        padding: EdgeInsets.only(
                                          left: 12,
                                          bottom: 8,
                                        ),
                                        child: Text(
                                          'Please confirm permission to store the photos.',
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                    // Save button
                                    SizedBox(
                                      width: double.infinity,
                                      height: 51,
                                      child: ElevatedButton(
                                        onPressed: isSavingPerson
                                            ? null
                                            : () async {
                                                if (!mounted ||
                                                    !context.mounted) {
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

                                                if (!formKey.currentState!
                                                    .validate()) {
                                                  return;
                                                }

                                                if (isPickingPhotos ||
                                                    FamiliarPersonPhotoPicker
                                                        .isPicking) {
                                                  showMessage(
                                                    context,
                                                    'Please wait until photo selection is complete.',
                                                  );
                                                  return;
                                                }

                                                final photoError =
                                                    FamiliarPersonPhotoPicker.validatePhotoCount(
                                                      selectedPhotos.length,
                                                    );

                                                if (photoError != null) {
                                                  showMessage(
                                                    context,
                                                    photoError,
                                                  );
                                                  return;
                                                }

                                                if (isSavingPerson) {
                                                  return;
                                                }

                                                if (!photoConsentAttested) {
                                                  setSheetState(() {
                                                    showConsentError = true;
                                                  });
                                                  return;
                                                }

                                                if (_streamPatientId !=
                                                        patientId ||
                                                    _streamUserId !=
                                                        sessionUid) {
                                                  showMessage(
                                                    context,
                                                    'Invalid session.',
                                                  );
                                                  return;
                                                }

                                                setSheetState(() {
                                                  isSavingPerson = true;
                                                });

                                                bool closeSheet = false;

                                                try {
                                                  final result =
                                                      await FamiliarPeopleService.createFamiliarPerson(
                                                        patientId: patientId,
                                                        personId: personId,
                                                        fullName:
                                                            nameController.text,
                                                        relationshipType:
                                                            relationshipController
                                                                .text,
                                                        gender: selectedGender!,
                                                        memoryCue:
                                                            memoryController
                                                                .text,
                                                        photos:
                                                            List<
                                                              FamiliarPersonPhoto
                                                            >.of(
                                                              selectedPhotos,
                                                            ),
                                                        photoConsentAttested:
                                                            photoConsentAttested,
                                                      );

                                                  if (!mounted ||
                                                      !context.mounted) {
                                                    return;
                                                  }

                                                  if (!_isPeopleSessionValid ||
                                                      !_canManagePeople ||
                                                      _streamPatientId !=
                                                          patientId ||
                                                      _streamUserId !=
                                                          sessionUid) {
                                                    return;
                                                  }

                                                  closeSheet = true;

                                                  Navigator.pop(sheetContext);

                                                  showMessage(
                                                    this.context,
                                                    result['alreadyCreated'] ==
                                                            true
                                                        ? 'Person was already saved. Please check their details.'
                                                        : 'Familiar person added successfully.',
                                                  );
                                                } on FirebaseFunctionsException catch (
                                                  error
                                                ) {
                                                  if (mounted &&
                                                      context.mounted) {
                                                    showMessage(
                                                      context,
                                                      error.message ?? 'Unable to save this person.',
                                                    );
                                                  }
                                                } catch (_) {
                                                  if (mounted &&
                                                      context.mounted) {
                                                    showMessage(
                                                      context,
                                                      'Unable to confirm saving. Please try again.',
                                                    );
                                                  }
                                                } finally {
                                                  if (!closeSheet &&
                                                      mounted &&
                                                      context.mounted) {
                                                    setSheetState(() {
                                                      isSavingPerson = false;
                                                    });
                                                  }
                                                }
                                              },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: purple,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              15,
                                            ),
                                          ),
                                        ),
                                        child: isSavingPerson
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2.5,
                                                    ),
                                              )
                                            : const Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(Icons.check, size: 19),
                                                  SizedBox(width: 7),
                                                  Text(
                                                    'Save person',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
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
                ), // Padding
              ), // AbsorbPointer
            ); // PopScope
          },
        );
      },
    );
  }

  Future<void> showEditPersonSheet(
    String personId,
    List<Map<String, String>> people,
  ) async {
    if (!mounted) return;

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

    final patientId = _streamPatientId!;
    final sessionUid = _streamUserId!;

    final revision = int.tryParse(person['revision'] ?? '');
    final photoCount = int.tryParse(person['photoCount'] ?? '') ?? 0;
    final photoVersion = person['photoVersion'] ?? '';
    final consentRevoked = person['consentStatus'] == 'revoked';

    if (revision == null || revision < 0) {
      showMessage(context, 'Invalid person information.');
      return;
    }

    nameController.text = person['name'] ?? '';
    relationshipController.text = person['relationship'] ?? '';
    memoryController.text = person['memory'] ?? '';

    final gender = person['gender'];

    selectedGender = gender == 'Male' || gender == 'Female' ? gender : null;

    final formKey = GlobalKey<FormState>();
    final List<FamiliarPersonPhoto> selectedPhotos = [];

    bool isPickingPhotos = false;
    bool isSavingPerson = false;
    bool replacePhotos = false;
    bool photoConsentAttested = false;

    String? sheetError;

    String? validateText(String? value, int maxLength, String label) {
      if (value == null || value.trim().isEmpty) {
        return 'Please enter $label.';
      }

      if (value.length > maxLength) {
        return 'Maximum $maxLength characters.';
      }

      return null;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> removePerson() async {
              if (!mounted ||
                  !context.mounted ||
                  isSavingPerson ||
                  isPickingPhotos ||
                  FamiliarPersonPhotoPicker.isPicking) {
                return;
              }

              if (!_isPeopleSessionValid ||
                  !_canManagePeople ||
                  _streamPatientId != patientId ||
                  _streamUserId != sessionUid) {
                setSheetState(() {
                  sheetError = 'Access denied.';
                });
                return;
              }

              final confirmed = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (dialogContext) {
                  return AlertDialog(
                    title: const Text('Remove person?'),
                    content: Text(
                      'Are you sure you want to remove '
                      '${person['name'] ?? 'this person'} '
                      'from the familiar people list? '
                      'Their information and stored photos '
                      'will be removed. This action cannot be undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(dialogContext, false);
                        },
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(dialogContext, true);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red,
                        ),
                        child: const Text('Remove'),
                      ),
                    ],
                  );
                },
              );

              if (confirmed != true || !mounted || !context.mounted) {
                return;
              }

              if (!_isPeopleSessionValid ||
                  !_canManagePeople ||
                  _streamPatientId != patientId ||
                  _streamUserId != sessionUid ||
                  isSavingPerson) {
                return;
              }

              setSheetState(() {
                isSavingPerson = true;
                sheetError = null;
              });

              bool closeSheet = false;

              try {
                final cleanupComplete =
                    await FamiliarPeopleService.removeFamiliarPerson(
                      patientId: patientId,
                      personId: personId,
                      expectedRevision: revision,
                    );

                if (!mounted || !context.mounted) {
                  return;
                }

                if (!_isPeopleSessionValid ||
                    !_canManagePeople ||
                    _streamPatientId != patientId ||
                    _streamUserId != sessionUid) {
                  return;
                }

                closeSheet = true;

                Navigator.pop(sheetContext);

                showMessage(
                  this.context,
                  cleanupComplete
                      ? 'Familiar person removed successfully.'
                      : 'Person removed. Photo cleanup is pending.',
                );
              } on FirebaseFunctionsException catch (error) {
                if (mounted && context.mounted) {
                  setSheetState(() {
                    sheetError =
                        error.message ?? 'Unable to remove this person.';
                  });
                }
              } catch (_) {
                if (mounted && context.mounted) {
                  setSheetState(() {
                    sheetError =
                        'Unable to confirm removal. Refresh and try again.';
                  });
                }
              } finally {
                if (!closeSheet && mounted && context.mounted) {
                  setSheetState(() {
                    isSavingPerson = false;
                  });
                }
              }
            }

            Future<void> savePerson() async {
              if (!mounted || !context.mounted || isSavingPerson) {
                return;
              }

              if (!_isPeopleSessionValid ||
                  !_canManagePeople ||
                  _streamPatientId != patientId ||
                  _streamUserId != sessionUid) {
                setSheetState(() {
                  sheetError = 'Access denied.';
                });
                return;
              }

              if (!formKey.currentState!.validate()) {
                return;
              }

              if (isPickingPhotos || FamiliarPersonPhotoPicker.isPicking) {
                setSheetState(() {
                  sheetError = 'Please wait until photo selection is complete.';
                });
                return;
              }

              if (replacePhotos) {
                final photoError = FamiliarPersonPhotoPicker.validatePhotoCount(
                  selectedPhotos.length,
                );

                if (photoError != null) {
                  setSheetState(() {
                    sheetError = photoError;
                  });
                  return;
                }

                if (!photoConsentAttested) {
                  setSheetState(() {
                    sheetError =
                        'Please confirm permission to store the photos.';
                  });
                  return;
                }
              }

              setSheetState(() {
                isSavingPerson = true;
                sheetError = null;
              });

              bool closeSheet = false;

              try {
                await FamiliarPeopleService.updateFamiliarPerson(
                  patientId: patientId,
                  personId: personId,
                  fullName: nameController.text,
                  relationshipType: relationshipController.text,
                  gender: selectedGender!,
                  memoryCue: memoryController.text,
                  expectedRevision: revision,
                  replacementPhotos: replacePhotos
                      ? List<FamiliarPersonPhoto>.of(selectedPhotos)
                      : null,
                  photoConsentAttested: photoConsentAttested,
                );

                if (!mounted || !context.mounted) return;

                if (!_isPeopleSessionValid ||
                    !_canManagePeople ||
                    _streamPatientId != patientId ||
                    _streamUserId != sessionUid) {
                  return;
                }

                closeSheet = true;

                Navigator.pop(sheetContext);

                showMessage(
                  this.context,
                  'Familiar person updated successfully.',
                );
              } on FirebaseFunctionsException catch (error) {
                if (mounted && context.mounted) {
                  setSheetState(() {
                    sheetError =
                        error.message ?? 'Unable to update this person.';
                  });
                }
              } catch (_) {
                if (mounted && context.mounted) {
                  setSheetState(() {
                    sheetError =
                        'Unable to confirm the update. Refresh and try again.';
                  });
                }
              } finally {
                if (!closeSheet && mounted && context.mounted) {
                  setSheetState(() {
                    isSavingPerson = false;
                  });
                }
              }
            }

            return PopScope(
              canPop: !isSavingPerson && !isPickingPhotos,
              child: AbsorbPointer(
                absorbing: isSavingPerson,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Container(
                    height: MediaQuery.of(context).size.height * 0.91,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(25),
                      ),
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
                                  onPressed: isPickingPhotos
                                      ? null
                                      : () => Navigator.pop(sheetContext),
                                  icon: const Icon(
                                    Icons.arrow_back,
                                    color: purple,
                                  ),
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
                                  onPressed: isPickingPhotos
                                      ? null
                                      : () => Navigator.pop(sheetContext),
                                  icon: const Icon(
                                    Icons.close,
                                    color: subtitle,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: Form(
                              key: formKey,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  13,
                                  5,
                                  13,
                                  20,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _addPersonLabel('Current photos'),

                                    const SizedBox(height: 12),

                                    if (photoCount > 0)
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: List.generate(
                                          photoCount,
                                          (index) => FamiliarPersonAvatar(
                                            patientId: patientId,
                                            sessionUid: sessionUid,
                                            personId: personId,
                                            photoVersion: photoVersion,
                                            photoIndex: index,
                                            initials: person['initials'] ?? '?',
                                            size: 80,
                                            allowed:
                                                _isPeopleSessionValid &&
                                                _canManagePeople,
                                          ),
                                        ),
                                      )
                                    else
                                      const Text(
                                        'No saved photos available.',
                                        style: TextStyle(
                                          color: subtitle,
                                          fontSize: 12,
                                        ),
                                      ),

                                    const SizedBox(height: 8),

                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      activeThumbColor: purple,
                                      title: Text(
                                        photoCount > 0
                                            ? 'Replace existing photos'
                                            : 'Add photos',
                                        style: const TextStyle(
                                          color: darkPurple,
                                          fontSize: 13,
                                        ),
                                      ),
                                      value: replacePhotos,
                                      onChanged:
                                          isPickingPhotos || consentRevoked
                                          ? null
                                          : (value) {
                                              setSheetState(() {
                                                replacePhotos = value;
                                                sheetError = null;
                                                photoConsentAttested = false;

                                                if (!value) {
                                                  selectedPhotos.clear();
                                                }
                                              });
                                            },
                                    ),

                                    if (consentRevoked)
                                      const Text(
                                        'Consent must be reviewed before replacing photos.',
                                        style: TextStyle(
                                          color: Colors.red,
                                          fontSize: 12,
                                        ),
                                      ),

                                    if (replacePhotos) ...[
                                      _buildPhotoSelection(
                                        context: context,
                                        setSheetState: setSheetState,
                                        selectedPhotos: selectedPhotos,
                                        isPickingPhotos: isPickingPhotos,
                                        onPickingChanged: (value) {
                                          setSheetState(() {
                                            isPickingPhotos = value;
                                          });
                                        },
                                      ),

                                      const SizedBox(height: 8),

                                      const Text(
                                        'Existing photos will only be removed after successful saving.',
                                        style: TextStyle(
                                          color: subtitle,
                                          fontSize: 11,
                                        ),
                                      ),

                                      CheckboxListTile(
                                        value: photoConsentAttested,
                                        activeColor: purple,
                                        contentPadding: EdgeInsets.zero,
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                        title: const Text(
                                          'I confirm that this person has '
                                          'given permission to store their '
                                          'new photos in MemorEye.',
                                          style: TextStyle(
                                            color: darkPurple,
                                            fontSize: 12,
                                          ),
                                        ),
                                        onChanged: (value) {
                                          setSheetState(() {
                                            photoConsentAttested =
                                                value ?? false;
                                            sheetError = null;
                                          });
                                        },
                                      ),
                                    ],

                                    const SizedBox(height: 18),

                                    _addPersonLabel('Name'),
                                    const SizedBox(height: 7),

                                    _addPersonField(
                                      controller: nameController,
                                      hint: 'Enter name',
                                      validator: (value) =>
                                          validateText(value, 150, 'the name'),
                                    ),

                                    const SizedBox(height: 14),

                                    _addPersonLabel('Relationship'),
                                    const SizedBox(height: 7),

                                    _addPersonField(
                                      controller: relationshipController,
                                      hint: 'Enter relationship',
                                      validator: (value) => validateText(
                                        value,
                                        100,
                                        'the relationship',
                                      ),
                                    ),

                                    const SizedBox(height: 14),

                                    _addPersonLabel('Gender'),
                                    const SizedBox(height: 7),

                                    DropdownButtonFormField<String>(
                                      initialValue: selectedGender,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        hintText: 'Select gender',
                                        prefixIcon: const Icon(
                                          Icons.person_outline,
                                          color: purple,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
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
                                      validator: (value) => validateText(
                                        value,
                                        1000,
                                        'a memory or story',
                                      ),
                                    ),

                                    const SizedBox(height: 18),

                                    if (sheetError != null) ...[
                                      Text(
                                        sheetError!,
                                        style: const TextStyle(
                                          color: Colors.red,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                    ],

                                    SizedBox(
                                      width: double.infinity,
                                      height: 51,
                                      child: ElevatedButton(
                                        onPressed: isSavingPerson
                                            ? null
                                            : savePerson,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: purple,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              15,
                                            ),
                                          ),
                                        ),
                                        child: isSavingPerson
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2.5,
                                                    ),
                                              )
                                            : const Text(
                                                '✓  Save changes',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                      ),
                                    ),

                                    const SizedBox(height: 12),

                                    Center(
                                      child: TextButton.icon(
                                        onPressed:
                                            isSavingPerson || isPickingPhotos
                                            ? null
                                            : removePerson,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: purple,
                                        ),
                                        label: const Text('Remove person'),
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
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _removeSelectedPhoto({
    required BuildContext context,
    required StateSetter setSheetState,
    required List<FamiliarPersonPhoto> selectedPhotos,
    required FamiliarPersonPhoto photo,
  }) {
    if (!mounted || !context.mounted) return;
    if (FamiliarPersonPhotoPicker.isPicking) return;
    if (!_isPeopleSessionValid || !_canManagePeople) {
      showMessage(context, 'Access denied.');
      return;
    }

    setSheetState(() {
      selectedPhotos.remove(photo);
    });
  }

  Future<void> _replaceSelectedPhoto({
    required BuildContext context,
    required StateSetter setSheetState,
    required List<FamiliarPersonPhoto> selectedPhotos,
    required FamiliarPersonPhoto photo,
    required ValueChanged<bool> onPickingChanged,
  }) async {
    if (!mounted || !context.mounted) return;

    if (!_isPeopleSessionValid || !_canManagePeople) {
      showMessage(context, 'Access denied.');
      return;
    }

    if (FamiliarPersonPhotoPicker.isPicking) return;

    if (!selectedPhotos.contains(photo)) return;

    onPickingChanged(true);

    try {
      final replacement = await FamiliarPersonPhotoPicker.pickPhotos(
        currentCount: FamiliarPersonPhotoPicker.maxPhotos - 1,
      );

      if (!mounted || !context.mounted) return;

      if (!_isPeopleSessionValid || !_canManagePeople) {
        showMessage(context, 'Access denied.');
        return;
      }

      if (replacement.isEmpty) return;

      final index = selectedPhotos.indexOf(photo);

      if (index == -1) return;

      setSheetState(() {
        selectedPhotos[index] = replacement.first;
      });
    } on PhotoSelectionException catch (error) {
      if (mounted &&
          context.mounted &&
          _isPeopleSessionValid &&
          _canManagePeople) {
        showMessage(context, error.message);
      }
    } catch (_) {
      if (mounted &&
          context.mounted &&
          _isPeopleSessionValid &&
          _canManagePeople) {
        showMessage(context, 'Unable to replace photo. Please try again.');
      }
    } finally {
      if (mounted && context.mounted) {
        onPickingChanged(false);
      }
    }
  }

  Future<void> _showPhotoPreview(
    BuildContext context,
    FamiliarPersonPhoto photo,
  ) async {
    if (!mounted || !context.mounted) return;
    if (FamiliarPersonPhotoPicker.isPicking) return;
    if (!_isPeopleSessionValid || !_canManagePeople) {
      showMessage(context, 'Access denied.');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        if (!_isPeopleSessionValid || !_canManagePeople) {
          return const AlertDialog(content: Text('Access denied.'));
        }

        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Photo preview',
                        style: TextStyle(
                          color: darkPurple,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                      },
                      icon: const Icon(Icons.close, color: purple),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: MediaQuery.of(dialogContext).size.height * 0.45,
                  width: double.infinity,
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: Image.memory(
                      photo.bytes,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return const Center(
                          child: Text(
                            'Unable to display this photo.',
                            style: TextStyle(color: subtitle),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Make sure the face is clear and visible.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: subtitle, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhotoSelection({
    required BuildContext context,
    required StateSetter setSheetState,
    required List<FamiliarPersonPhoto> selectedPhotos,
    required bool isPickingPhotos,
    required ValueChanged<bool> onPickingChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _addPersonLabel('Person photos *'),

        const SizedBox(height: 8),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Add 1–3 photos',
              style: TextStyle(color: subtitle, fontSize: 12),
            ),
            Text(
              '${selectedPhotos.length}/${FamiliarPersonPhotoPicker.maxPhotos} photos',
              style: const TextStyle(
                color: purple,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ...selectedPhotos.map(
              (photo) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: isPickingPhotos
                            ? null
                            : () => _showPhotoPreview(context, photo),
                        child: Container(
                          width: 90,
                          height: 90,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: lavender,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                photo.bytes,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return const Center(
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      color: purple,
                                    ),
                                  );
                                },
                              ),
                              const Positioned(
                                bottom: 5,
                                right: 5,
                                child: CircleAvatar(
                                  radius: 12,
                                  backgroundColor: Colors.black54,
                                  child: Icon(
                                    Icons.zoom_in,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Material(
                          color: Colors.black54,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Remove photo',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 16,
                            ),
                            onPressed: isPickingPhotos
                                ? null
                                : () => _removeSelectedPhoto(
                                    context: context,
                                    setSheetState: setSheetState,
                                    selectedPhotos: selectedPhotos,
                                    photo: photo,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: isPickingPhotos
                        ? null
                        : () => _replaceSelectedPhoto(
                            context: context,
                            setSheetState: setSheetState,
                            selectedPhotos: selectedPhotos,
                            photo: photo,
                            onPickingChanged: onPickingChanged,
                          ),
                    child: const Text(
                      'Replace',
                      style: TextStyle(
                        color: purple,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (selectedPhotos.length < FamiliarPersonPhotoPicker.maxPhotos)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: isPickingPhotos
                    ? null
                    : () async {
                        if (!mounted || !context.mounted) {
                          return;
                        }

                        if (!_isPeopleSessionValid || !_canManagePeople) {
                          showMessage(context, 'Access denied.');
                          return;
                        }
                        if (FamiliarPersonPhotoPicker.isPicking) return;
                        onPickingChanged(true);

                        try {
                          final photos =
                              await FamiliarPersonPhotoPicker.pickPhotos(
                                currentCount: selectedPhotos.length,
                              );

                          if (!mounted || !context.mounted) {
                            return;
                          }

                          if (!_isPeopleSessionValid || !_canManagePeople) {
                            showMessage(context, 'Access denied.');
                            return;
                          }

                          setSheetState(() {
                            selectedPhotos.addAll(photos);
                          });
                        } on PhotoSelectionException catch (error) {
                          if (mounted &&
                              context.mounted &&
                              _isPeopleSessionValid &&
                              _canManagePeople) {
                            showMessage(context, error.message);
                          }
                        } catch (_) {
                          if (mounted &&
                              context.mounted &&
                              _isPeopleSessionValid &&
                              _canManagePeople) {
                            showMessage(
                              context,
                              'Unable to select photos. Please try again.',
                            );
                          }
                        } finally {
                          if (mounted && context.mounted) {
                            onPickingChanged(false);
                          }
                        }
                      },
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: lavender,
                    border: Border.all(color: borderColor),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isPickingPhotos)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: purple,
                            strokeWidth: 2,
                          ),
                        )
                      else
                        const Icon(
                          Icons.add_a_photo_outlined,
                          color: purple,
                          size: 25,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        isPickingPhotos ? 'Loading...' : 'Add photos',
                        style: const TextStyle(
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

        const SizedBox(height: 8),

        const Text(
          'Add clear photos of the same person for face recognition.',
          style: TextStyle(color: subtitle, fontSize: 11, height: 1.4),
        ),
      ],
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
    required String photoVersion,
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
          FamiliarPersonAvatar(
            patientId: _streamPatientId,
            sessionUid: _streamUserId,
            personId: personId,
            photoVersion: photoVersion,
            initials: initials,
            allowed: _isPeopleSessionValid && _canViewPeople,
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
