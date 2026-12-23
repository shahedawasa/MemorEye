import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'caregiver_session.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'familiar_person_photo_picker.dart';
import 'session_service.dart';
import 'registration_service.dart';

class PatientOnboardingScreen extends StatefulWidget {
  const PatientOnboardingScreen({super.key});

  @override
  State<PatientOnboardingScreen> createState() =>
      _PatientOnboardingScreenState();
}

class _PatientOnboardingScreenState extends State<PatientOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();

  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF302044);
  static const bool _useEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
    defaultValue: true,
  );

  final fullNameController = TextEditingController();
  final nationalityController = TextEditingController();
  final addressController = TextEditingController();

  final relationshipController = TextEditingController();

  final emergencyNameController = TextEditingController();
  final emergencyPhoneController = TextEditingController();
  final emergencyRelationshipController = TextEditingController();

  DateTime? selectedDate;
  String? selectedGender;
  String? selectedMaritalStatus;
  String? selectedStage;
  String? selectedLanguage;

  bool isLoading = false;
  FamiliarPersonPhoto? _selectedPhoto;
  bool _isPickingPhoto = false;

  final genderOptions = <String, String>{'male': 'Male', 'female': 'Female'};

  final maritalStatusOptions = <String, String>{
    'single': 'Single',
    'married': 'Married',
    'divorced': 'Divorced',
    'widowed': 'Widowed',
  };

  final stageOptions = <String, String>{
    'mild': 'Early stage',
    'moderate': 'Middle stage',
    'severe': 'Late stage',
  };

  final languageOptions = <String, String>{'ar': 'Arabic', 'en': 'English'};

  @override
  void dispose() {
    fullNameController.dispose();
    nationalityController.dispose();
    addressController.dispose();
    relationshipController.dispose();
    emergencyNameController.dispose();
    emergencyPhoneController.dispose();
    emergencyRelationshipController.dispose();

    super.dispose();
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 16),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: darkPurple,
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: purple),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE5DDF0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE5DDF0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: purple, width: 1.5),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool requiredField = true,
    TextInputType keyboardType = TextInputType.text,
    int maxLength = 150,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLength: maxLength,
        decoration: _decoration(label, icon).copyWith(counterText: ''),
        validator: (value) {
          if (requiredField && (value == null || value.trim().isEmpty)) {
            return 'This field is required';
          }
          return null;
        },
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required IconData icon,
    required Map<String, String> options,
    required String? value,
    required ValueChanged<String?> onChanged,
    bool requiredField = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: _decoration(label, icon),
        items: options.entries.map((entry) {
          return DropdownMenuItem<String>(
            value: entry.key,
            child: Text(entry.value),
          );
        }).toList(),
        onChanged: onChanged,
        validator: (value) {
          if (requiredField && value == null) {
            return 'Please select an option';
          }
          return null;
        },
      ),
    );
  }

  Future<void> _pickPatientPhoto() async {
    if (isLoading || _isPickingPhoto) {
      return;
    }

    setState(() => _isPickingPhoto = true);

    try {
      final photo = await FamiliarPersonPhotoPicker.pickSinglePhoto();

      if (!mounted || photo == null) {
        return;
      }

      setState(() => _selectedPhoto = photo);
    } on PhotoSelectionException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Could not select the patient photo.');
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Widget _patientPhotoSection() {
    final photo = _selectedPhoto;
    final disabled = isLoading || _isPickingPhoto;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE5DDF0)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: Container(
              width: 80,
              height: 80,
              color: const Color(0xFFF0EAF9),
              child: photo == null
                  ? const Icon(Icons.person_outline, color: purple, size: 38)
                  : Image.memory(photo.bytes, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  photo == null ? 'Add patient photo' : 'Photo selected',
                  style: const TextStyle(
                    color: darkPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Choose a clear photo of the patient.',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: disabled ? null : _pickPatientPhoto,
                  icon: const Icon(Icons.photo_library_outlined, color: purple),
                  label: Text(
                    _isPickingPhoto
                        ? 'Selecting...'
                        : photo == null
                        ? 'Choose photo'
                        : 'Change photo',
                    style: const TextStyle(color: purple),
                  ),
                ),
                if (photo != null)
                  TextButton(
                    onPressed: disabled
                        ? null
                        : () {
                            setState(() {
                              _selectedPhoto = null;
                            });
                          },
                    child: const Text(
                      'Remove',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime(1955, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );

    if (date != null && mounted) {
      setState(() => selectedDate = date);
    }
  }

  String get formattedDate {
    if (selectedDate == null) return '';

    final date = selectedDate!;

    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  void _showMessage(String message, {bool success = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? purple : Colors.red,
      ),
    );
  }

  Future<void> _openHome(String uid) async {
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Authentication session changed.');
    }

    final destination = await SessionService.restoreSession();

    if (destination != SessionDestination.home ||
        FirebaseAuth.instance.currentUser?.uid != uid ||
        CaregiverSession.caregiverId != uid ||
        CaregiverSession.caregiverRole != 'primary') {
      SessionService.clearSession();
      throw StateError('Patient access is not authorized.');
    }

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  Future<void> completeRegistration() async {
    if (isLoading || _isPickingPhoto) {
      return;
    }

    if (_formKey.currentState?.validate() != true) {
      return;
    }

    if (selectedDate == null) {
      _showMessage('Please select the date of birth.');
      return;
    }

    if (selectedGender == null ||
        selectedStage == null ||
        selectedLanguage == null) {
      _showMessage('Please complete all required fields.');
      return;
    }

    final emergencyPhone = emergencyPhoneController.text.trim();

    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(emergencyPhone)) {
      _showMessage('Enter a valid international emergency phone number.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _showMessage('Authentication required. Please log in.');
      return;
    }

    setState(() => isLoading = true);

    try {
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);

      final userDoc = await userRef.get(
        const GetOptions(source: Source.server),
      );

      final userData = userDoc.data();

      if (userData == null ||
          userData['role'] != 'caregiver' ||
          userData['isActive'] != true) {
        throw StateError('Invalid caregiver account.');
      }

      if (userData['profileCompleted'] == false) {
        if (!_useEmulators && _selectedPhoto == null) {
          _showMessage('Please select a patient photo.');
          return;
        }
        final result = await RegistrationService.completePatientProfile(
          photoBytes: _selectedPhoto?.bytes,
          fullName: fullNameController.text.trim(),
          dateOfBirth: formattedDate,
          gender: selectedGender!,
          nationality: nationalityController.text.trim().isEmpty
              ? null
              : nationalityController.text.trim(),
          maritalStatus: selectedMaritalStatus,
          address: addressController.text.trim(),
          alzheimerStage: selectedStage!,
          preferredLanguage: selectedLanguage!,
          relationshipToPatient: relationshipController.text.trim(),
          emergencyContactName: emergencyNameController.text.trim(),
          emergencyContactPhone: emergencyPhone,
          emergencyContactRelationship: emergencyRelationshipController.text
              .trim(),
        );

        if (result['success'] != true ||
            result['profileCompleted'] != true ||
            result['patientId'] != userData['patientId']) {
          throw StateError('Unexpected backend response.');
        }
      } else if (userData['profileCompleted'] != true) {
        throw StateError('Invalid registration state.');
      }

      final updatedUser = await userRef.get(
        const GetOptions(source: Source.server),
      );

      final updatedData = updatedUser.data();

      if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
          updatedData == null ||
          updatedData['profileCompleted'] != true ||
          updatedData['isActive'] != true ||
          updatedData['role'] != 'caregiver' ||
          updatedData['patientId'] != userData['patientId']) {
        throw StateError('Profile completion not confirmed.');
      }

      await _openHome(user.uid);
    } on FirebaseFunctionsException catch (e) {
      _showMessage('Registration failed: ${e.code}');
    } on FirebaseException catch (e) {
      _showMessage('Firebase error: ${e.code}');
    } catch (e) {
      _showMessage('Could not confirm registration. Please try again.');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> _logout() async {
    if (isLoading) return;

    setState(() => isLoading = true);

    try {
      await SessionService.logout();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      _showMessage('Could not sign out. Please try again.');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FC),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFFF8F6FC),
        title: const Text(
          'Complete Patient Profile',
          style: TextStyle(
            color: darkPurple,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: (isLoading || _isPickingPhoto) ? null : _logout,
            icon: const Icon(Icons.logout, color: purple),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tell us about your loved one',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: darkPurple,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Complete the patient information to finish '
                  'setting up your MemorEye account.',
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),

                _sectionTitle(
                  _useEmulators
                      ? 'Patient Photo (Optional)'
                      : 'Patient Photo (Required)',
                ),
                _patientPhotoSection(),

                _sectionTitle('Personal Information'),

                _textField(
                  controller: fullNameController,
                  label: 'Patient Full Name',
                  icon: Icons.person_outline,
                ),

                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: InkWell(
                    onTap: _selectDate,
                    borderRadius: BorderRadius.circular(15),
                    child: InputDecorator(
                      decoration: _decoration(
                        'Date of Birth',
                        Icons.calendar_today_outlined,
                      ),
                      child: Text(
                        selectedDate == null
                            ? 'Select date of birth'
                            : formattedDate,
                      ),
                    ),
                  ),
                ),

                _dropdown(
                  label: 'Gender',
                  icon: Icons.person_outline,
                  options: genderOptions,
                  value: selectedGender,
                  onChanged: (value) {
                    setState(() => selectedGender = value);
                  },
                ),

                _textField(
                  controller: nationalityController,
                  label: 'Nationality (Optional)',
                  icon: Icons.flag_outlined,
                  requiredField: false,
                  maxLength: 100,
                ),

                _dropdown(
                  label: 'Marital Status (Optional)',
                  icon: Icons.people_outline,
                  options: maritalStatusOptions,
                  value: selectedMaritalStatus,
                  requiredField: false,
                  onChanged: (value) {
                    setState(() => selectedMaritalStatus = value);
                  },
                ),

                _textField(
                  controller: addressController,
                  label: 'Address',
                  icon: Icons.location_on_outlined,
                  maxLength: 500,
                ),

                _sectionTitle('Medical Information'),

                _dropdown(
                  label: "Alzheimer's Stage",
                  icon: Icons.medical_services_outlined,
                  options: stageOptions,
                  value: selectedStage,
                  onChanged: (value) {
                    setState(() => selectedStage = value);
                  },
                ),

                _dropdown(
                  label: 'Preferred Language',
                  icon: Icons.language,
                  options: languageOptions,
                  value: selectedLanguage,
                  onChanged: (value) {
                    setState(() => selectedLanguage = value);
                  },
                ),

                _sectionTitle('Caregiver Information'),

                _textField(
                  controller: relationshipController,
                  label: 'Your Relationship to Patient',
                  icon: Icons.family_restroom,
                  maxLength: 100,
                ),

                _sectionTitle('Emergency Contact'),

                _textField(
                  controller: emergencyNameController,
                  label: 'Emergency Contact Name',
                  icon: Icons.person_outline,
                ),

                _textField(
                  controller: emergencyPhoneController,
                  label: 'Phone Number (+962...)',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  maxLength: 16,
                ),

                _textField(
                  controller: emergencyRelationshipController,
                  label: 'Relationship to Patient',
                  icon: Icons.people_outline,
                  maxLength: 100,
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: (isLoading || _isPickingPhoto)
                        ? null
                        : completeRegistration,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Complete Registration',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
