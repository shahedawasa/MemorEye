import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'address_picker_screen.dart';
import 'caregiver_session.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Temporary in-memory patient profile for UI development only.
/// This is not saved to Firebase and will be cleared when the app restarts.
class PatientInfoDraft {
  static Map<String, dynamic> data = {};

  static void clear() => data = {};
}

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
  String? photoPath;

  String address = '';
  double? latitude;
  double? longitude;

  static const genderOptions = ['Male', 'Female', 'Other'];

  static const maritalOptions = ['Single', 'Married', 'Widowed', 'Divorced'];

  static const stageOptions = ['Early stage', 'Middle stage', 'Late stage'];

  @override
  void initState() {
    super.initState();

    final saved = PatientInfoDraft.data;
    final existingPatient = CaregiverSession.patientData ?? <String, dynamic>{};

    final emergencyContact = existingPatient['emergencyContact'] is Map
        ? Map<String, dynamic>.from(existingPatient['emergencyContact'] as Map)
        : <String, dynamic>{};

    fullNameController.text =
        (saved['fullName'] ?? existingPatient['fullName'] ?? '').toString();

    nationalityController.text =
        (saved['nationality'] ?? existingPatient['nationality'] ?? '')
            .toString();

    emergencyNameController.text =
        (saved['emergencyContactName'] ?? emergencyContact['name'] ?? '')
            .toString();

    emergencyPhoneController.text =
        (saved['emergencyContactPhone'] ?? emergencyContact['phone'] ?? '')
            .toString();

    emergencyRelationshipController.text =
        (saved['emergencyContactRelationship'] ??
                emergencyContact['relationship'] ??
                '')
            .toString();

    final rawDate = saved['dateOfBirth'] ?? existingPatient['dateOfBirth'];

    if (rawDate is DateTime) {
      selectedDate = rawDate;
    } else if (rawDate is Timestamp) {
      selectedDate = rawDate.toDate();
    } else if (rawDate is String) {
      selectedDate = DateTime.tryParse(rawDate);
    }

    selectedGender = _validOption(
      saved['gender'] ?? existingPatient['gender'],
      genderOptions,
    );

    selectedMaritalStatus = _validOption(
      saved['maritalStatus'] ?? existingPatient['maritalStatus'],
      maritalOptions,
    );

    selectedAlzheimerStage = _validOption(
      saved['alzheimerStage'] ?? existingPatient['alzheimerStage'],
      stageOptions,
    );

    photoPath = saved['photoPath'] as String?;

    address = (saved['address'] ?? existingPatient['address'] ?? '').toString();

    final rawLatitude = saved['latitude'] ?? existingPatient['latitude'];

    final rawLongitude = saved['longitude'] ?? existingPatient['longitude'];

    latitude = rawLatitude is num ? rawLatitude.toDouble() : null;

    longitude = rawLongitude is num ? rawLongitude.toDouble() : null;
  }

  String? _validOption(dynamic value, List<String> options) {
    final text = value?.toString();
    return options.contains(text) ? text : null;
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
    if (!isPrimary) return;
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

    if (date != null) {
      setState(() {
        selectedDate = date;
      });
    }
  }

  // Select patient photo from gallery.
  Future<void> pickPhoto() async {
    if (!isPrimary) return;
    try {
      final picker = ImagePicker();

      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1000,
      );

      if (image != null && mounted) {
        setState(() {
          photoPath = image.path;
        });
      }
    } catch (e) {
      if (!mounted) return;

      _message('Unable to select photo. Please try again.', isError: true);
    }
  }

  // Open the actual OpenStreetMap screen.
  Future<void> openAddressPicker() async {
    if (!isPrimary) return;
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const AddressPickerScreen()),
    );

    if (result == null || !mounted) return;

    setState(() {
      address = (result['address'] ?? '').toString();

      latitude = (result['latitude'] as num?)?.toDouble();

      longitude = (result['longitude'] as num?)?.toDouble();
    });
  }

  // Save patient information temporarily in local memory.
  void saveInfo() {
    if (!isPrimary) return;
    if (selectedDate == null) {
      _message('Please select the patient date of birth.', isError: true);
      return;
    }

    if (address.isEmpty) {
      _message(
        'Please select the patient address from the map.',
        isError: true,
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    if (selectedGender == null ||
        selectedMaritalStatus == null ||
        selectedAlzheimerStage == null) {
      _message('Please complete all required selection fields.', isError: true);
      return;
    }

    PatientInfoDraft.data = {
      'fullName': fullNameController.text.trim(),
      'dateOfBirth': selectedDate,
      'age': age,
      'gender': selectedGender,
      'nationality': nationalityController.text.trim(),
      'maritalStatus': selectedMaritalStatus,
      'alzheimerStage': selectedAlzheimerStage,
      'emergencyContactName': emergencyNameController.text.trim(),
      'emergencyContactPhone': emergencyPhoneController.text.trim(),
      'emergencyContactRelationship': emergencyRelationshipController.text
          .trim(),
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'photoPath': photoPath,
    };

    // Temporary local draft only.
    // No Firestore write at this stage.
    _message('Patient information saved temporarily on this device.');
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
    return Scaffold(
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
              _sectionTitle('Patient Photo', optional: true),
              const SizedBox(height: 12),
              _photoSection(),

              const SizedBox(height: 22),

              // Full Name
              _sectionTitle('Full Name'),
              const SizedBox(height: 9),

              _textField(
                readOnly: !isPrimary,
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
                readOnly: !isPrimary,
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

              // Emergency Contact
              _sectionTitle('Emergency Contact'),
              const SizedBox(height: 9),

              _textField(
                readOnly: !isPrimary,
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
                readOnly: !isPrimary,
                controller: emergencyPhoneController,
                hint: 'Contact phone number',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                validator: (value) {
                  final digits = (value ?? '').replaceAll(
                    RegExp(r'[^0-9]'),
                    '',
                  );

                  if (digits.length < 7 || digits.length > 15) {
                    return 'Enter a valid phone number (7–15 digits).';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 12),

              _textField(
                readOnly: !isPrimary,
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
                    onPressed: saveInfo,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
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
                  onPressed: cancelChanges,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: purple,
                    side: const BorderSide(color: border, width: 1.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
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

  // Patient photo section
  Widget _photoSection() {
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
          Container(
            width: 66,
            height: 66,
            decoration: const BoxDecoration(
              color: lavender,
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,

            child: photoPath == null
                ? const Icon(Icons.person_outline, color: purple, size: 35)
                : Image.file(File(photoPath!), fit: BoxFit.cover),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  photoPath == null ? 'Add patient photo' : 'Photo selected',
                  style: const TextStyle(
                    color: darkPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 5),

                const Text(
                  'Choose a photo from your device',
                  style: TextStyle(color: muted, fontSize: 10),
                ),

                const SizedBox(height: 8),

                if (isPrimary)
                  Row(
                    children: [
                      GestureDetector(
                        onTap: pickPhoto,
                        child: const Text(
                          'Choose photo',
                          style: TextStyle(
                            color: purple,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (photoPath != null) ...[
                        const SizedBox(width: 14),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              photoPath = null;
                            });
                          },
                          child: const Text(
                            'Remove',
                            style: TextStyle(
                              color: red,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  const Text(
                    'Patient photo',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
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
      onTap: isPrimary ? pickDate : null,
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

      onChanged: isPrimary ? onChanged : null,
    );
  }

  // Address field connected to OpenStreetMap
  Widget _addressField() {
    return InkWell(
      onTap: isPrimary ? openAddressPicker : null,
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
