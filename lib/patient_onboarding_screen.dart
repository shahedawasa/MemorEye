import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'caregiver_session.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'patient_info_screen.dart';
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
    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);

    final userDoc = await db.collection('users').doc(uid).get(server);

    final userData = userDoc.data();

    if (userData == null ||
        userData['role'] != 'caregiver' ||
        userData['isActive'] != true ||
        userData['profileCompleted'] != true) {
      throw StateError('Invalid caregiver profile.');
    }

    final patientId = userData['patientId'];

    if (patientId is! String || patientId.trim().isEmpty) {
      throw StateError('Patient is not linked.');
    }

    final patientRef = db.collection('patients').doc(patientId);

    final assignmentDoc = await patientRef
        .collection('caregiverAssignments')
        .doc(uid)
        .get(server);

    final assignmentData = assignmentDoc.data();

    if (assignmentData == null ||
        assignmentData['isActive'] != true ||
        assignmentData['caregiverId'] != uid ||
        assignmentData['role'] != 'primary') {
      throw StateError('Invalid caregiver assignment.');
    }

    final patientDoc = await patientRef.get(server);
    final patientData = patientDoc.data();

    if (patientData == null ||
        patientData['isActive'] != true ||
        patientData['primaryCaregiverUid'] != uid) {
      throw StateError('Patient access is not authorized.');
    }

    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null || currentUser.uid != uid) {
      throw StateError('Authentication session changed.');
    }

    if (!mounted) return;

    CaregiverSession.clear();
    PatientInfoDraft.clear();

    CaregiverSession.caregiverId = uid;
    CaregiverSession.caregiverName =
        userData['fullName']?.toString() ?? 'Caregiver';
    CaregiverSession.caregiverEmail =
        userData['email']?.toString() ?? currentUser.email ?? '';
    CaregiverSession.caregiverRole = 'primary';
    CaregiverSession.patientId = patientId;
    CaregiverSession.patientData = patientData;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  Future<void> completeRegistration() async {
    if (isLoading) return;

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
        final result = await RegistrationService.completePatientProfile(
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

      _showMessage('Patient profile completed successfully.', success: true);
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
      await FirebaseAuth.instance.signOut();

      CaregiverSession.clear();
      PatientInfoDraft.clear();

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
            onPressed: isLoading ? null : _logout,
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
                    onPressed: isLoading ? null : completeRegistration,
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
