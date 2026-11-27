import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'caregiver_session.dart' as session;

class CaregiverSession {
  static String name = '';
  static DateTime? dateOfBirth;
  static String relationship = '';
  static String phone = '';
  static String email = '';
  static String address = '';
  static String? photoPath;
}

class CaregiverInfoScreen extends StatefulWidget {
  const CaregiverInfoScreen({super.key});

  @override
  State<CaregiverInfoScreen> createState() => _CaregiverInfoScreenState();
}

class _CaregiverInfoScreenState extends State<CaregiverInfoScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EBFA);
  static const background = Color(0xFFF8F6FC);
  static const border = Color(0xFFE7E1F0);
  static const muted = Color(0xFF80758F);
  static const red = Color(0xFFC85A65);
  bool get isPrimaryCaregiver =>
      session.CaregiverSession.caregiverRole == 'primary';

  String? selectedRelationship;

  final otherRelationshipController = TextEditingController();

  final _formKey = GlobalKey<FormState>();

  final relationshipController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final addressController = TextEditingController();

  DateTime? selectedDate;
  String? photoPath;
  bool saved = false;

  @override
  void initState() {
    super.initState();
    const relationships = [
      'Son',
      'Daughter',
      'Wife',
      'Brother',
      'Sister',
      'Other',
    ];

    final savedRelationship = CaregiverSession.relationship;

    if (relationships.contains(savedRelationship)) {
      selectedRelationship = savedRelationship;
    } else if (savedRelationship.isNotEmpty) {
      selectedRelationship = 'Other';
      otherRelationshipController.text = savedRelationship;
    }
    selectedDate = CaregiverSession.dateOfBirth;
    relationshipController.text = CaregiverSession.relationship;
    phoneController.text = CaregiverSession.phone;
    emailController.text = CaregiverSession.email;
    addressController.text = CaregiverSession.address;
    photoPath = CaregiverSession.photoPath;
  }

  @override
  void dispose() {
    relationshipController.dispose();
    phoneController.dispose();
    emailController.dispose();
    addressController.dispose();
    otherRelationshipController.dispose();
    super.dispose();
  }

  int? get age {
    if (selectedDate == null) return null;

    final today = DateTime.now();
    int result = today.year - selectedDate!.year;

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

  Future<void> pickDate() async {
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? DateTime(1985, 1, 1),
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: 'Select date of birth',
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

  Future<void> pickPhoto() async {
    try {
      final picker = ImagePicker();

      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1000,
      );

      if (image != null) {
        setState(() {
          photoPath = image.path;
        });
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to select photo. Please try again.'),
        ),
      );
    }
  }

  void removePhoto() {
    setState(() {
      photoPath = null;
    });
  }

  Future<void> openAddressPicker() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const AddressPickerDialog(),
    );

    if (result != null) {
      setState(() {
        addressController.text = result['address'] ?? '';
      });
    }
  }

  void saveInfo() {
    if (selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select your date of birth.'),
          backgroundColor: red,
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    CaregiverSession.dateOfBirth = selectedDate;
    CaregiverSession.relationship = selectedRelationship == 'Other'
        ? otherRelationshipController.text.trim()
        : selectedRelationship!;
    CaregiverSession.phone = phoneController.text.trim();
    CaregiverSession.email = emailController.text.trim();
    CaregiverSession.address = addressController.text.trim();
    CaregiverSession.photoPath = photoPath;

    setState(() {
      saved = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Caregiver information saved successfully.'),
        backgroundColor: Color(0xFF4A8A61),
      ),
    );
  }

  void cancelChanges() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!isPrimaryCaregiver) {
      return Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, color: purple, size: 55),
                  const SizedBox(height: 16),
                  const Text(
                    'Access restricted',
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Only the Primary Caregiver can access caregiver information.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Go back'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: darkPurple,
        elevation: 0,
        title: const Text(
          'Caregiver Info',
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
              // Caregiver photo
              _sectionTitle('Caregiver Photo', optional: true),
              const SizedBox(height: 12),
              _photoSection(),

              const SizedBox(height: 25),

              // Date of birth
              _sectionTitle('Date of Birth'),
              const SizedBox(height: 9),
              InkWell(
                onTap: pickDate,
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
                      const Icon(
                        Icons.calendar_month_outlined,
                        color: purple,
                        size: 21,
                      ),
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
              ),

              const SizedBox(height: 16),

              // Age
              _sectionTitle('Age'),
              const SizedBox(height: 9),
              Container(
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
              ),

              const SizedBox(height: 22),

              // Relationship
              _sectionTitle('Relationship to Patient'),
              const SizedBox(height: 9),

              DropdownButtonFormField<String>(
                initialValue: selectedRelationship,
                isExpanded: true,
                decoration: InputDecoration(
                  hintText: 'Select relationship',
                  hintStyle: const TextStyle(color: muted, fontSize: 12),
                  prefixIcon: const Icon(
                    Icons.people_outline,
                    color: purple,
                    size: 20,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 15,
                  ),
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
                ),
                items: const [
                  DropdownMenuItem(value: 'Son', child: Text('Son')),
                  DropdownMenuItem(value: 'Daughter', child: Text('Daughter')),
                  DropdownMenuItem(value: 'Wife', child: Text('Wife')),
                  DropdownMenuItem(value: 'Brother', child: Text('Brother')),
                  DropdownMenuItem(value: 'Sister', child: Text('Sister')),
                  DropdownMenuItem(value: 'Other', child: Text('Other')),
                ],
                onChanged: (value) {
                  setState(() {
                    selectedRelationship = value;

                    if (value != 'Other') {
                      otherRelationshipController.clear();
                    }
                  });
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please select a relationship.';
                  }
                  return null;
                },
              ),

              if (selectedRelationship == 'Other') ...[
                const SizedBox(height: 12),
                _textField(
                  controller: otherRelationshipController,
                  hint: 'Please specify your relationship',
                  icon: Icons.edit_outlined,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please specify your relationship.';
                    }
                    return null;
                  },
                ),
              ],

              const SizedBox(height: 18),

              // Phone
              _sectionTitle('Phone Number'),
              const SizedBox(height: 9),
              _textField(
                controller: phoneController,
                hint: 'Enter your phone number',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                validator: (value) {
                  final digits = (value ?? '').replaceAll(
                    RegExp(r'[^0-9]'),
                    '',
                  );

                  if (digits.isEmpty) {
                    return 'Please enter your phone number.';
                  }

                  if (digits.length < 7 || digits.length > 15) {
                    return 'Enter a valid phone number (7–15 digits).';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // Email
              _sectionTitle('Email Address'),
              const SizedBox(height: 9),
              _textField(
                controller: emailController,
                hint: 'Enter your email address',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  final email = (value ?? '').trim();

                  if (email.isEmpty) {
                    return 'Please enter your email address.';
                  }

                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Please enter a valid email address.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // Home address
              _sectionTitle('Home Address'),
              const SizedBox(height: 9),
              InkWell(
                onTap: openAddressPicker,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 58),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: border),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        color: purple,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          addressController.text.isEmpty
                              ? 'Choose your home address'
                              : addressController.text,
                          style: TextStyle(
                            color: addressController.text.isEmpty
                                ? muted
                                : darkPurple,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const Icon(Icons.map_outlined, color: purple, size: 20),
                    ],
                  ),
                ),
              ),

              if (addressController.text.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6, left: 3),
                  child: Text(
                    'Please select your home address.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ),

              const SizedBox(height: 28),

              // Save
              SizedBox(
                width: double.infinity,
                height: 53,
                child: ElevatedButton(
                  onPressed: () {
                    if (addressController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please select your home address.'),
                          backgroundColor: red,
                        ),
                      );
                      return;
                    }
                    saveInfo();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: purple,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Save Caregiver Info',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

              const SizedBox(height: 11),

              // Cancel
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
                  photoPath == null ? 'Add your photo' : 'Photo selected',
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
                        onTap: removePhoto,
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(color: darkPurple, fontSize: 13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: muted, fontSize: 12),
        prefixIcon: Icon(icon, color: purple, size: 20),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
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
      ),
    );
  }
}

// Sample address picker for the prototype.
class AddressPickerDialog extends StatefulWidget {
  const AddressPickerDialog({super.key});

  @override
  State<AddressPickerDialog> createState() => _AddressPickerDialogState();
}

class _AddressPickerDialogState extends State<AddressPickerDialog> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EBFA);

  final locations = [
    'Abdoun, Amman',
    'Jabal Amman, Amman',
    'Shmeisani, Amman',
    'Sweifieh, Amman',
    'Khalda, Amman',
    'Downtown, Amman',
  ];

  String? selectedLocation;
  late final TextEditingController labelController;

  @override
  void initState() {
    super.initState();
    labelController = TextEditingController();
  }

  @override
  void dispose() {
    labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose Home Address',
                style: TextStyle(
                  color: darkPurple,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Select a sample location on the map of Amman.',
                style: TextStyle(color: Color(0xFF80758F), fontSize: 12),
              ),
              const SizedBox(height: 16),

              // Illustrative sample map
              Container(
                height: 190,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE8F5),
                  borderRadius: BorderRadius.circular(17),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      top: 35,
                      left: -20,
                      child: Transform.rotate(
                        angle: -0.25,
                        child: Container(
                          width: 330,
                          height: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 115,
                      left: -15,
                      child: Transform.rotate(
                        angle: 0.2,
                        child: Container(
                          width: 340,
                          height: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 70,
                      child: Container(
                        width: 12,
                        height: 200,
                        color: Colors.white,
                      ),
                    ),
                    const Positioned(
                      top: 12,
                      left: 12,
                      child: Text(
                        'AMMAN',
                        style: TextStyle(
                          color: Color(0xFF887BA0),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    ...List.generate(locations.length, (index) {
                      final positions = [
                        const [0.66, 0.32],
                        const [0.36, 0.38],
                        const [0.49, 0.20],
                        const [0.30, 0.67],
                        const [0.76, 0.57],
                        const [0.50, 0.78],
                      ];

                      final x = positions[index][0];
                      final y = positions[index][1];

                      return Align(
                        alignment: Alignment(x * 2 - 1, y * 2 - 1),
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              selectedLocation = locations[index];
                              labelController.text = locations[index];
                            });
                          },
                          child: Icon(
                            Icons.location_on,
                            size: selectedLocation == locations[index]
                                ? 35
                                : 28,
                            color: selectedLocation == locations[index]
                                ? purple
                                : const Color(0xFF9C8BB8),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),

              const SizedBox(height: 15),
              const Text(
                'Available locations',
                style: TextStyle(
                  color: darkPurple,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),

              ...locations.map((location) {
                final selected = selectedLocation == location;

                return InkWell(
                  onTap: () {
                    setState(() {
                      selectedLocation = location;
                      labelController.text = location;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 10,
                    ),
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: selected ? lavender : Colors.white,
                      border: Border.all(
                        color: selected ? purple : const Color(0xFFE7E1F0),
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          color: selected ? purple : const Color(0xFF80758F),
                          size: 18,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            location,
                            style: const TextStyle(
                              color: darkPurple,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (selected)
                          const Icon(
                            Icons.check_circle,
                            color: purple,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                );
              }),

              const SizedBox(height: 8),
              const Text(
                'Address label',
                style: TextStyle(
                  color: darkPurple,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 7),
              TextField(
                controller: labelController,
                decoration: InputDecoration(
                  hintText: 'Edit address label',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF8F6FC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                style: const TextStyle(color: darkPurple, fontSize: 12),
              ),

              const SizedBox(height: 17),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: purple,
                        side: const BorderSide(color: Color(0xFFE7E1F0)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed:
                          selectedLocation == null ||
                              labelController.text.trim().isEmpty
                          ? null
                          : () {
                              Navigator.pop(context, {
                                'address': labelController.text.trim(),
                              });
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: purple,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFFE7E1F0),
                      ),
                      child: const Text('Use address'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
