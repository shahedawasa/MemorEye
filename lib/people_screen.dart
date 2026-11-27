import 'package:flutter/material.dart';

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
  final List<Map<String, String>> people = [
    {
      'name': 'Sarah Mitchell',
      'initials': 'SM',
      'relationship': 'Daughter',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'}'s oldest daughter and primary caregiver.",
      'memory':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'} loves telling the story of Sarah’s first day.",
    },
    {
      'name': 'James Mitchell',
      'initials': 'JM',
      'relationship': 'Son',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'}'s son. Visits every Sunday afternoon.",
      'memory':
          "James and ${CaregiverSession.patientData?['fullName'] ?? 'the patient'} used to repair old radios together.",
    },
    {
      'name': 'Margaret Mitchell',
      'initials': 'MM',
      'relationship': 'Wife',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'}'s wife of 52 years.",
      'memory': 'They met at a community dance in 1971.',
    },
    {
      'name': 'Dr. Robert Lee',
      'initials': 'RL',
      'relationship': 'Doctor',
      'description':
          "${CaregiverSession.patientData?['fullName'] ?? 'The patient'}'s trusted family doctor.",
      'memory':
          "Robert has cared for ${CaregiverSession.patientData?['fullName'] ?? 'the patient'} for many years.",
    },
  ];

  final nameController = TextEditingController();
  final relationshipController = TextEditingController();
  final descriptionController = TextEditingController();
  final memoryController = TextEditingController();

  String? newPersonPhoto;
  String? selectedGender;

  void showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  @override
  Widget build(BuildContext context) {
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
                    child: const Icon(Icons.add, color: Colors.white, size: 26),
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
                          'MemorEye gently shares names and memories through the glasses.',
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
            ...people.asMap().entries.map((entry) {
              final index = entry.key;
              final person = entry.value;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _personCard(
                  context,
                  index: index,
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
                                          final picker = ImagePicker();
                                          final image = await picker.pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 80,
                                            maxWidth: 1000,
                                          );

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
                                          final picker = ImagePicker();
                                          final image = await picker.pickImage(
                                            source: ImageSource.gallery,
                                            imageQuality: 80,
                                            maxWidth: 1000,
                                          );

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
                                      if (!formKey.currentState!.validate()) {
                                        return;
                                      }

                                      final name = nameController.text.trim();

                                      final initials = name
                                          .split(' ')
                                          .where((part) => part.isNotEmpty)
                                          .take(2)
                                          .map((part) => part[0].toUpperCase())
                                          .join();

                                      setState(() {
                                        people.add({
                                          'name': name,
                                          'initials': initials,
                                          'relationship': relationshipController
                                              .text
                                              .trim(),
                                          'gender': selectedGender!,
                                          'memory': memoryController.text
                                              .trim(),
                                          'photo': photoPath ?? '',
                                        });
                                      });

                                      Navigator.pop(sheetContext);

                                      showMessage(
                                        this.context,
                                        'Person added successfully.',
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

  Future<void> showEditPersonSheet(int index) async {
    final person = people[index];

    nameController.text = person['name'] ?? '';
    relationshipController.text = person['relationship'] ?? '';
    memoryController.text = person['memory'] ?? '';

    selectedGender = person['gender'];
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
                                          final image = await ImagePicker()
                                              .pickImage(
                                                source: ImageSource.gallery,
                                                imageQuality: 80,
                                                maxWidth: 1000,
                                              );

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
                                      Center(
                                        child: TextButton.icon(
                                          onPressed: () async {
                                            // اتركي كود الحذف الحالي كما هو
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
                                          ),
                                        ),
                                      ),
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
                                      if (!formKey.currentState!.validate()) {
                                        return;
                                      }

                                      final name = nameController.text.trim();

                                      final initials = name
                                          .split(' ')
                                          .where((part) => part.isNotEmpty)
                                          .take(2)
                                          .map((part) => part[0].toUpperCase())
                                          .join();

                                      setState(() {
                                        people[index] = {
                                          ...people[index],
                                          'name': name,
                                          'initials': initials,
                                          'relationship': relationshipController
                                              .text
                                              .trim(),
                                          'gender': selectedGender!,
                                          'memory': memoryController.text
                                              .trim(),
                                          'photo': photoPath ?? '',
                                        };
                                      });

                                      Navigator.pop(sheetContext);

                                      showMessage(
                                        this.context,
                                        'Person updated successfully.',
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
                                      onPressed: () async {
                                        final confirm = await showDialog<bool>(
                                          context: sheetContext,
                                          builder: (dialogContext) {
                                            return AlertDialog(
                                              title: const Text(
                                                'Delete person?',
                                              ),
                                              content: const Text(
                                                'Are you sure you want to remove this person?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        dialogContext,
                                                        false,
                                                      ),
                                                  child: const Text('Cancel'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        dialogContext,
                                                        true,
                                                      ),
                                                  child: const Text(
                                                    'Delete',
                                                    style: TextStyle(
                                                      color: Color(0xFFC85A65),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        );

                                        if (confirm == true) {
                                          setState(() {
                                            people.removeAt(index);
                                          });

                                          if (sheetContext.mounted) {
                                            Navigator.pop(sheetContext);
                                          }

                                          showMessage(
                                            this.context,
                                            'Person deleted successfully.',
                                          );
                                        }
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
    required int index,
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
                    InkWell(
                      onTap: () => showEditPersonSheet(index),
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
