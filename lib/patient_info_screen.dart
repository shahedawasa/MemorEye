import 'package:flutter/material.dart';

import 'address_picker_screen.dart';
import 'caregiver_session.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'familiar_person_photo_picker.dart';

import 'package:cloud_functions/cloud_functions.dart';

import 'patient_service.dart';
import 'session_service.dart';
import 'patient_photo_avatar.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

class PatientInfoScreen extends StatefulWidget {
  const PatientInfoScreen({super.key});

  @override
  State<PatientInfoScreen> createState() => _PatientInfoScreenState();
  bool get isPrimary => CaregiverSession.caregiverRole == 'primary';
}

class _PatientInfoScreenState extends State<PatientInfoScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EBFA);
  static const background = Color(0xFFF8F6FC);
  static const border = Color(0xFFE7E1F0);
  static const muted = Color(0xFF80758F);
  static const red = Color(0xFFC85A65);
  static const green = Color(0xFF4A8A61);
  bool get isPrimary => CaregiverSession.caregiverRole == 'primary';
  bool get canEdit => CaregiverSession.canEditPatientProfile && !_isSaving;

  final _formKey = GlobalKey<FormState>();

  final fullNameController = TextEditingController();
  final nationalityController = TextEditingController();
  final emergencyNameController = TextEditingController();
  final emergencyPhoneController = TextEditingController();
  final emergencyRelationshipController = TextEditingController();

  DateTime? selectedDate;
  String? selectedGender;
  String? selectedMaritalStatus;
  String? selectedAlzheimerStage;

  String? selectedPreferredLanguage;
  bool _isSaving = false;

  String address = '';
  double? latitude;
  double? longitude;

  static const genderOptions = ['Male', 'Female'];

  static const maritalOptions = ['Single', 'Married', 'Widowed', 'Divorced'];

  static const stageOptions = ['Early stage', 'Middle stage', 'Late stage'];

  static const languageOptions = ['Arabic', 'English'];

  static const genderMapping = {'Male': 'male', 'Female': 'female'};

  static const maritalMapping = {
    'Single': 'single',
    'Married': 'married',
    'Widowed': 'widowed',
    'Divorced': 'divorced',
  };

  static const stageMapping = {
    'Early stage': 'mild',
    'Middle stage': 'moderate',
    'Late stage': 'severe',
  };

  static const languageMapping = {'Arabic': 'ar', 'English': 'en'};
  Future<void> _changePatientPhoto() async {
    if (!canEdit || !isPrimary) return;

    final patientId = CaregiverSession.patientId;
    final sessionUid = CaregiverSession.caregiverId;

    if (patientId == null ||
        sessionUid == null ||
        FirebaseAuth.instance.currentUser?.uid != sessionUid) {
      return;
    }

    bool sessionIsValid() {
      return mounted &&
          CaregiverSession.patientId == patientId &&
          CaregiverSession.caregiverId == sessionUid &&
          CaregiverSession.canEditPatientProfile &&
          isPrimary &&
          FirebaseAuth.instance.currentUser?.uid == sessionUid;
    }

    setState(() => _isSaving = true);

    try {
      final patient = await FirebaseFirestore.instance
          .collection('patients')
          .doc(patientId)
          .get(const GetOptions(source: Source.server));

      if (!mounted || !sessionIsValid()) return;

      if (!patient.exists) {
        throw StateError('Patient information unavailable.');
      }

      final rawPhotoPath = patient.data()?['profilePhotoPath'];

      if (rawPhotoPath != null && rawPhotoPath is! String) {
        throw StateError('Invalid patient photo information.');
      }

      final expectedPhotoPath = rawPhotoPath as String?;

      final selectedPhoto = await FamiliarPersonPhotoPicker.pickSinglePhoto();

      if (!mounted || selectedPhoto == null || !sessionIsValid()) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Change patient photo?'),
            content: const Text(
              'The selected photo will replace the current '
              'patient profile photo.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Change photo'),
              ),
            ],
          );
        },
      );

      if (confirmed != true || !sessionIsValid()) return;

      final result = await PatientService.replacePatientProfilePhoto(
        patientId: patientId,
        expectedPhotoPath: expectedPhotoPath,
        photoBytes: selectedPhoto.bytes,
      );

      if (!mounted || !sessionIsValid()) return;

      CaregiverSession.patientData = {
        ...?CaregiverSession.patientData,
        'profilePhotoPath': result['profilePhotoPath'],
      };

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['cleanupComplete'] == true
                ? 'Patient photo updated successfully.'
                : 'Photo updated. Previous photo cleanup is pending.',
          ),
        ),
      );
    } on PhotoSelectionException catch (error) {
      if (mounted && sessionIsValid()) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted && sessionIsValid()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Unable to update patient photo.'),
          ),
        );
      }
    } catch (_) {
      if (mounted && sessionIsValid()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to confirm the photo update. Please refresh.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();

    if (!CaregiverSession.canViewPatientInfo) {
      return;
    }

    final existingPatient = CaregiverSession.patientData ?? <String, dynamic>{};

    final emergencyContact = existingPatient['emergencyContact'] is Map
        ? Map<String, dynamic>.from(existingPatient['emergencyContact'] as Map)
        : <String, dynamic>{};

    fullNameController.text = (existingPatient['fullName'] ?? '').toString();

    nationalityController.text = (existingPatient['nationality'] ?? '')
        .toString();

    emergencyNameController.text = (emergencyContact['name'] ?? '').toString();

    emergencyPhoneController.text = (emergencyContact['phone'] ?? '')
        .toString();

    emergencyRelationshipController.text =
        (emergencyContact['relationship'] ?? '').toString();

    final rawDate = existingPatient['dateOfBirth'];

    if (rawDate is Timestamp) {
      selectedDate = rawDate.toDate().toUtc();
    } else if (rawDate is DateTime) {
      selectedDate = rawDate;
    } else if (rawDate is String) {
      selectedDate = DateTime.tryParse(rawDate);
    }

    selectedGender = _optionFromBackend(
      existingPatient['gender'],
      genderMapping,
    );

    selectedMaritalStatus = _optionFromBackend(
      existingPatient['maritalStatus'],
      maritalMapping,
    );

    selectedAlzheimerStage = _optionFromBackend(
      existingPatient['alzheimerStage'],
      stageMapping,
    );

    selectedPreferredLanguage = _optionFromBackend(
      existingPatient['preferredLanguage'],
      languageMapping,
    );

    address = (existingPatient['address'] ?? '').toString();

    final rawLatitude = existingPatient['latitude'];
    final rawLongitude = existingPatient['longitude'];

    latitude = rawLatitude is num ? rawLatitude.toDouble() : null;

    longitude = rawLongitude is num ? rawLongitude.toDouble() : null;
  }

  String? _optionFromBackend(dynamic value, Map<String, String> mapping) {
    if (value is! String) return null;

    final normalizedValue = value.trim().toLowerCase();

    for (final entry in mapping.entries) {
      if (entry.value.toLowerCase() == normalizedValue ||
          entry.key.toLowerCase() == normalizedValue) {
        return entry.key;
      }
    }

    return null;
  }

  @override
  void dispose() {
    fullNameController.dispose();
    nationalityController.dispose();
    emergencyNameController.dispose();
    emergencyPhoneController.dispose();
    emergencyRelationshipController.dispose();

    super.dispose();
  }

  // Calculate age automatically from date of birth.
  int? get age {
    if (selectedDate == null) return null;

    final today = DateTime.now();

    var result = today.year - selectedDate!.year;

    if (today.month < selectedDate!.month ||
        (today.month == selectedDate!.month && today.day < selectedDate!.day)) {
      result--;
    }

    return result;
  }

  String get formattedDate {
    if (selectedDate == null) return 'YYYY-MM-DD';

    final date = selectedDate!;

    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  // Select date of birth.
  Future<void> pickDate() async {
    if (!canEdit) return;
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime(1948, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select patient date of birth',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: purple,
              onPrimary: Colors.white,
              onSurface: darkPurple,
            ),
          ),
          child: child!,
        );
      },
    );

    if (date != null && mounted && canEdit) {
      setState(() {
        selectedDate = date;
      });
    }
  }

  // Open the actual OpenStreetMap screen.
  Future<void> openAddressPicker() async {
    if (!canEdit) return;
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const AddressPickerScreen()),
    );

    if (result == null || !mounted || !canEdit) return;

    setState(() {
      address = (result['address'] ?? '').toString();

      latitude = (result['latitude'] as num?)?.toDouble();

      longitude = (result['longitude'] as num?)?.toDouble();
    });
  }

  Future<void> saveInfo() async {
    if (!CaregiverSession.canEditPatientProfile || _isSaving) {
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (selectedDate == null) {
      _message('Please select the patient date of birth.', isError: true);
      return;
    }

    if (address.trim().isEmpty) {
      _message('Please select the patient address.', isError: true);
      return;
    }

    final gender = genderMapping[selectedGender];
    final maritalStatus = maritalMapping[selectedMaritalStatus];
    final stage = stageMapping[selectedAlzheimerStage];
    final language = languageMapping[selectedPreferredLanguage];

    if (gender == null || stage == null || language == null) {
      _message('Please complete all required selection fields.', isError: true);
      return;
    }

    final phone = emergencyPhoneController.text.trim();

    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(phone)) {
      _message('Enter a valid international phone number.', isError: true);
      return;
    }

    final patientId = CaregiverSession.patientId;
    final caregiverId = CaregiverSession.caregiverId;

    if (patientId == null || caregiverId == null) {
      _message('Invalid session.', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    bool updateConfirmed = false;

    try {
      final result = await PatientService.updatePatientProfile(
        fullName: fullNameController.text,
        dateOfBirth: formattedDate,
        gender: gender,
        nationality: nationalityController.text,
        maritalStatus: maritalStatus,
        address: address,
        alzheimerStage: stage,
        preferredLanguage: language,
        emergencyContactName: emergencyNameController.text,
        emergencyContactPhone: phone,
        emergencyContactRelationship: emergencyRelationshipController.text,
      );

      if (result['success'] != true || result['patientId'] != patientId) {
        throw Exception('invalid-update-response');
      }

      updateConfirmed = true;

      final destination = await SessionService.restoreSession();

      if (destination != SessionDestination.home ||
          CaregiverSession.caregiverId != caregiverId ||
          CaregiverSession.patientId != patientId ||
          !CaregiverSession.isPrimaryCaregiver) {
        throw Exception('session-refresh-failed');
      }

      if (!mounted) return;

      _message('Patient information updated successfully.');
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;

      _message(
        e.code == 'permission-denied'
            ? 'You do not have permission to edit patient information.'
            : 'Unable to confirm the update. Please verify and try again.',
        isError: true,
      );
    } catch (_) {
      if (!mounted) return;

      _message(
        updateConfirmed
            ? 'Information saved, but session refresh failed. Please log in again.'
            : 'Unable to confirm the update. Please verify and try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _message(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: isError ? red : green),
    );
  }

  void cancelChanges() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!CaregiverSession.canViewPatientInfo) {
      return Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: darkPurple,
          elevation: 0,
          title: const Text('Patient Info'),
        ),
        body: const Center(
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
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: darkPurple,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'You do not have permission to view patient information.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        backgroundColor: background,

        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: darkPurple,
          elevation: 0,
          title: const Text(
            'Patient Info',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),

        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Patient Photo
                _sectionTitle('Patient Photo'),
                const SizedBox(height: 12),
                _photoSection(),

                const SizedBox(height: 22),

                // Full Name
                _sectionTitle('Full Name'),
                const SizedBox(height: 9),

                _textField(
                  readOnly: !canEdit,
                  controller: fullNameController,
                  hint: 'Enter patient full name',
                  icon: Icons.person_outline,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter the patient name.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // Date of Birth
                _sectionTitle('Date of Birth'),
                const SizedBox(height: 9),
                _dateField(),

                const SizedBox(height: 15),

                // Age
                _sectionTitle('Age'),
                const SizedBox(height: 9),
                _ageField(),

                const SizedBox(height: 18),

                // Gender
                _sectionTitle('Gender'),
                const SizedBox(height: 9),

                _dropdown(
                  value: selectedGender,
                  hint: 'Select gender',
                  icon: Icons.wc_outlined,
                  options: genderOptions,
                  onChanged: (value) {
                    setState(() {
                      selectedGender = value;
                    });
                  },
                ),

                const SizedBox(height: 18),

                // Nationality
                _sectionTitle('Nationality'),
                const SizedBox(height: 9),

                _textField(
                  readOnly: !canEdit,
                  controller: nationalityController,
                  hint: 'Enter nationality',
                  icon: Icons.flag_outlined,
                ),

                const SizedBox(height: 18),

                // Marital Status
                _sectionTitle('Marital Status'),
                const SizedBox(height: 9),

                _dropdown(
                  value: selectedMaritalStatus,
                  hint: 'Select marital status',
                  icon: Icons.people_outline,
                  options: maritalOptions,
                  onChanged: (value) {
                    setState(() {
                      selectedMaritalStatus = value;
                    });
                  },
                ),

                const SizedBox(height: 18),

                // Alzheimer Stage
                _sectionTitle('Alzheimer Stage'),
                const SizedBox(height: 9),

                _dropdown(
                  value: selectedAlzheimerStage,
                  hint: 'Select Alzheimer stage',
                  icon: Icons.health_and_safety_outlined,
                  options: stageOptions,
                  onChanged: (value) {
                    setState(() {
                      selectedAlzheimerStage = value;
                    });
                  },
                ),

                const SizedBox(height: 24),
                // Preferred Language
                _sectionTitle('Preferred Language'),
                const SizedBox(height: 9),

                _dropdown(
                  value: selectedPreferredLanguage,
                  hint: 'Select preferred language',
                  icon: Icons.language_outlined,
                  options: languageOptions,
                  onChanged: (value) {
                    setState(() {
                      selectedPreferredLanguage = value;
                    });
                  },
                ),

                const SizedBox(height: 24),
                // Emergency Contact
                _sectionTitle('Emergency Contact'),
                const SizedBox(height: 9),

                _textField(
                  readOnly: !canEdit,
                  controller: emergencyNameController,
                  hint: 'Contact full name',
                  icon: Icons.person_outline,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter the emergency contact name.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 12),

                _textField(
                  readOnly: !canEdit,
                  controller: emergencyPhoneController,
                  hint: 'Contact phone number',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (value) {
                    final phone = (value ?? '').trim();

                    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(phone)) {
                      return 'Enter a valid international phone number.';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 12),

                _textField(
                  readOnly: !canEdit,
                  controller: emergencyRelationshipController,
                  hint: 'Relationship to patient (e.g. Daughter)',
                  icon: Icons.family_restroom_outlined,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter the relationship.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 22),

                // Patient Address
                _sectionTitle('Patient Home Address'),
                const SizedBox(height: 9),
                _addressField(),

                const SizedBox(height: 28),

                // Save Button - Primary Caregiver only
                if (isPrimary) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 53,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : saveInfo,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: purple,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Save Patient Info',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 11),
                ],

                // Cancel Button - Available for both roles
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : cancelChanges,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: purple,
                      side: const BorderSide(color: border, width: 1.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Section title
  Widget _sectionTitle(String title, {bool optional = false}) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: darkPurple,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),

        if (optional) ...[
          const SizedBox(width: 6),
          const Text(
            '(Optional)',
            style: TextStyle(color: muted, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _photoSection() {
    final canViewPhoto = CaregiverSession.canViewPatientProfile;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          PatientPhotoAvatar(
            patientId: CaregiverSession.patientId,
            sessionUid: CaregiverSession.caregiverId,
            allowed: canViewPhoto,
            size: 66,
            backgroundColor: lavender,
            iconColor: purple,
            fallbackIcon: Icons.person_outline,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  canViewPhoto ? 'Patient photo' : 'Photo access restricted',
                  style: const TextStyle(
                    color: darkPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                if (isPrimary) ...[
                  const SizedBox(height: 5),
                  TextButton.icon(
                    onPressed: canEdit ? _changePatientPhoto : null,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Change photo'),
                    style: TextButton.styleFrom(
                      foregroundColor: purple,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Date of birth field
  Widget _dateField() {
    return InkWell(
      onTap: canEdit ? pickDate : null,
      borderRadius: BorderRadius.circular(14),

      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 15),

        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(14),
        ),

        child: Row(
          children: [
            const Icon(Icons.calendar_month_outlined, color: purple, size: 21),

            const SizedBox(width: 12),

            Expanded(
              child: Text(
                formattedDate,
                style: TextStyle(
                  color: selectedDate == null ? muted : darkPurple,
                  fontSize: 14,
                ),
              ),
            ),

            const Icon(Icons.keyboard_arrow_down, color: muted),
          ],
        ),
      ),
    );
  }

  // Automatically calculated age field
  Widget _ageField() {
    return Container(
      width: double.infinity,
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 15),

      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(14),
      ),

      alignment: Alignment.centerLeft,

      child: Row(
        children: [
          const Icon(Icons.cake_outlined, color: purple, size: 21),

          const SizedBox(width: 12),

          Text(
            age == null ? 'Automatically calculated' : '$age years',
            style: const TextStyle(
              color: darkPurple,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // Dropdown fields
  Widget _dropdown({
    required String? value,
    required String hint,
    required IconData icon,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,

      decoration: _inputDecoration(hint, icon),

      items: options.map((option) {
        return DropdownMenuItem(value: option, child: Text(option));
      }).toList(),

      onChanged: canEdit ? onChanged : null,
    );
  }

  // Address field connected to OpenStreetMap
  Widget _addressField() {
    return InkWell(
      onTap: canEdit ? openAddressPicker : null,
      borderRadius: BorderRadius.circular(14),

      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 58),

        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(14),
        ),

        child: Row(
          children: [
            const Icon(Icons.location_on_outlined, color: purple, size: 22),

            const SizedBox(width: 12),

            Expanded(
              child: Text(
                address.isEmpty ? 'Choose patient address on map' : address,
                style: TextStyle(
                  color: address.isEmpty ? muted : darkPurple,
                  fontSize: 13,
                ),
              ),
            ),

            const Icon(Icons.map_outlined, color: purple, size: 20),
          ],
        ),
      ),
    );
  }

  // Reusable text field
  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    bool readOnly = false,
  }) {
    return TextFormField(
      readOnly: readOnly,
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,

      style: const TextStyle(color: darkPurple, fontSize: 13),

      decoration: _inputDecoration(hint, icon),
    );
  }

  // Shared input decoration
  InputDecoration _inputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,

      hintStyle: const TextStyle(color: muted, fontSize: 12),

      prefixIcon: Icon(icon, color: purple, size: 20),

      filled: true,
      fillColor: Colors.white,

      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: purple, width: 1.5),
      ),

      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: red),
      ),

      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: red),
      ),
    );
  }
}
