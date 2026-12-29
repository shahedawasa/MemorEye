import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'caregiver_profile_service.dart';
import 'caregiver_session.dart';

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
  static const green = Color(0xFF4A8A61);

  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();

  late final String? _uid;
  late final Stream<User?> _authChanges;

  String _email = '';
  String _phone = '';
  String _relationship = '';
  String _role = '';
  String _gender = 'unspecified';

  bool _emailVerified = false;
  bool _loading = true;
  bool _busy = false;

  String? _error;
  String? _photoPath;
  Uint8List? _photoBytes;
  DateTime? _dateOfBirth;

  bool get _sessionValid =>
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid &&
      CaregiverSession.caregiverId == _uid;

  @override
  void initState() {
    super.initState();

    _uid = CaregiverSession.caregiverId;
    _authChanges = FirebaseAuth.instance.authStateChanges();

    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted || !_sessionValid) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: error ? red : green),
    );
  }

  String _errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      return error.message ?? 'Unable to complete the request.';
    }

    return 'Something went wrong. Please refresh and try again.';
  }

  Future<void> _loadProfile() async {
    if (!_sessionValid) {
      setState(() {
        _loading = false;
        _error = 'Access denied.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _photoBytes = null;
    });

    try {
      final data = await CaregiverProfileService.getProfile(uid: _uid!);
      final photo = await CaregiverProfileService.getPhoto(uid: _uid);

      if (!mounted || !_sessionValid) return;

      final rawDate = data['dateOfBirth'];
      final parsedDate = rawDate is String ? DateTime.tryParse(rawDate) : null;

      final rawGender = data['gender'];

      setState(() {
        _nameController.text = data['fullName']?.toString() ?? '';
        _addressController.text = data['address']?.toString() ?? '';

        _email = data['email']?.toString() ?? '';
        _phone = data['phoneE164']?.toString() ?? '';
        _relationship = data['relationshipToPatient']?.toString() ?? '';

        _emailVerified = data['emailVerified'] == true;
        _role = data['role'] == 'primary'
            ? 'Primary Caregiver'
            : 'Family Member';

        _gender = rawGender == 'male' || rawGender == 'female'
            ? rawGender as String
            : 'unspecified';

        _dateOfBirth =
            parsedDate != null &&
                !parsedDate.isBefore(DateTime(1920)) &&
                !parsedDate.isAfter(DateTime.now())
            ? parsedDate
            : null;

        _photoPath = photo.path;
        _photoBytes = photo.bytes;
      });

      CaregiverSession.caregiverName = _nameController.text;
    } catch (error) {
      if (!mounted || !_sessionValid) return;

      setState(() {
        _error = _errorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String? get _formattedDate {
    final date = _dateOfBirth;

    if (date == null) return null;

    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  int? get _age {
    final date = _dateOfBirth;

    if (date == null) return null;

    final now = DateTime.now();
    int age = now.year - date.year;

    if (now.month < date.month ||
        (now.month == date.month && now.day < date.day)) {
      age--;
    }

    return age;
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(2000, 1, 1),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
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

    if (!mounted || !_sessionValid || selected == null) return;

    setState(() => _dateOfBirth = selected);
  }

  Future<void> _saveProfile() async {
    if (_busy || !_sessionValid) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);

    try {
      final result = await CaregiverProfileService.updateProfile(
        uid: _uid!,
        fields: {
          'fullName': _nameController.text.trim(),
          'dateOfBirth': _formattedDate,
          'gender': _gender == 'unspecified' ? null : _gender,
          'address': _addressController.text.trim(),
        },
      );

      if (!mounted || !_sessionValid) return;

      CaregiverSession.caregiverName = result['fullName'] as String;

      _showMessage('Profile updated successfully.');
    } catch (error) {
      _showMessage(_errorMessage(error), error: true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _changePhoto() async {
    if (_busy || !_sessionValid) return;

    setState(() => _busy = true);

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (!mounted || !_sessionValid || image == null) return;

      if (await image.length() > 5 * 1024 * 1024) {
        _showMessage('Photo must not exceed 5 MB.', error: true);
        return;
      }

      final bytes = await image.readAsBytes();

      if (!mounted || !_sessionValid) return;

      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        _showMessage('Invalid photo size.', error: true);
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Save profile photo?'),
          content: Image.memory(
            bytes,
            height: 180,
            width: 180,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Text('Unable to preview this image.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (!mounted || !_sessionValid || confirmed != true) {
        return;
      }

      final result = await CaregiverProfileService.replacePhoto(
        uid: _uid!,
        photoBytes: bytes,
        expectedPhotoPath: _photoPath,
      );

      if (!mounted || !_sessionValid) return;

      setState(() {
        _photoPath = result['profilePhotoPath'] as String;
        _photoBytes = bytes;
      });

      _showMessage(
        result['cleanupComplete'] == true
            ? 'Profile photo updated.'
            : 'Photo updated. Old photo cleanup is pending.',
      );
    } catch (error) {
      _showMessage(_errorMessage(error), error: true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _removePhoto() async {
    if (_busy || !_sessionValid || _photoPath == null) return;

    setState(() => _busy = true);

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove profile photo?'),
          content: const Text('Your profile will use the default avatar.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove', style: TextStyle(color: red)),
            ),
          ],
        ),
      );

      if (!mounted || !_sessionValid || confirmed != true) {
        return;
      }

      final result = await CaregiverProfileService.removePhoto(
        uid: _uid!,
        expectedPhotoPath: _photoPath,
      );

      if (!mounted || !_sessionValid) return;

      setState(() {
        _photoPath = null;
        _photoBytes = null;
      });

      _showMessage(
        result['cleanupComplete'] == true
            ? 'Profile photo removed.'
            : 'Photo hidden. Storage cleanup is pending.',
      );
    } catch (error) {
      _showMessage(_errorMessage(error), error: true);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: darkPurple,
          elevation: 0,
          title: const Text(
            'My Profile',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        body: StreamBuilder<User?>(
          stream: _authChanges,
          initialData: FirebaseAuth.instance.currentUser,
          builder: (context, snapshot) {
            if (!_sessionValid || snapshot.data?.uid != _uid) {
              return const Center(child: Text('Access denied.'));
            }

            if (_loading) {
              return const Center(
                child: CircularProgressIndicator(color: purple),
              );
            }

            if (_error != null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadProfile,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return _buildForm();
          },
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
        children: [
          _photoSection(),
          const SizedBox(height: 24),

          _sectionTitle('Personal Information'),
          const SizedBox(height: 12),

          TextFormField(
            controller: _nameController,
            enabled: !_busy,
            maxLength: 150,
            decoration: _decoration('Full name', Icons.person_outline),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Please enter your full name.';
              }

              return null;
            },
          ),

          const SizedBox(height: 14),

          InkWell(
            onTap: _busy ? null : _pickDate,
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              decoration: _decoration(
                'Date of birth (Optional)',
                Icons.calendar_today_outlined,
              ),
              child: Row(
                children: [
                  Expanded(child: Text(_formattedDate ?? 'Select date')),
                  if (_dateOfBirth != null)
                    IconButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _dateOfBirth = null;
                            }),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  const Icon(Icons.keyboard_arrow_down, color: muted),
                ],
              ),
            ),
          ),

          if (_age != null) ...[
            const SizedBox(height: 8),
            Text('Age: $_age years', style: const TextStyle(color: muted)),
          ],

          const SizedBox(height: 16),

          DropdownButtonFormField<String>(
            initialValue: _gender,
            decoration: _decoration('Gender (Optional)', Icons.person_outline),
            items: const [
              DropdownMenuItem(
                value: 'unspecified',
                child: Text('Not specified'),
              ),
              DropdownMenuItem(value: 'male', child: Text('Male')),
              DropdownMenuItem(value: 'female', child: Text('Female')),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    setState(() {
                      _gender = value ?? 'unspecified';
                    });
                  },
          ),

          const SizedBox(height: 16),

          TextFormField(
            controller: _addressController,
            enabled: !_busy,
            maxLength: 500,
            maxLines: 2,
            decoration: _decoration(
              'Address (Optional)',
              Icons.location_on_outlined,
            ),
          ),

          const SizedBox(height: 24),
          _sectionTitle('Account Information'),
          const SizedBox(height: 12),

          _readOnlyField('Email address', _email, Icons.email_outlined),

          const SizedBox(height: 8),

          Row(
            children: [
              Icon(
                _emailVerified ? Icons.verified_outlined : Icons.info_outline,
                color: _emailVerified ? green : muted,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                _emailVerified ? 'Email verified' : 'Email not verified',
                style: TextStyle(
                  color: _emailVerified ? green : muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          _readOnlyField('Phone number', _phone, Icons.phone_outlined),

          const SizedBox(height: 16),

          _readOnlyField(
            'Relationship to patient',
            _relationship,
            Icons.people_outline,
          ),

          const SizedBox(height: 16),

          _readOnlyField('Account role', _role, Icons.shield_outlined),

          const SizedBox(height: 28),

          SizedBox(
            height: 53,
            child: ElevatedButton(
              onPressed: _busy ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save changes'),
            ),
          ),

          const SizedBox(height: 12),

          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _photoSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 45,
            backgroundColor: lavender,
            child: ClipOval(
              child: _photoBytes == null
                  ? const Icon(Icons.person_outline, color: purple, size: 45)
                  : Image.memory(
                      _photoBytes!,
                      width: 90,
                      height: 90,
                      fit: BoxFit.cover,
                      gaplessPlayback: false,
                      errorBuilder: (_, _, _) {
                        return const Icon(
                          Icons.person_outline,
                          color: purple,
                          size: 45,
                        );
                      },
                    ),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            CaregiverSession.caregiverName ?? 'Caregiver',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: darkPurple,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 6),

          Text(_role, style: const TextStyle(color: purple, fontSize: 12)),

          const SizedBox(height: 10),

          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            children: [
              TextButton.icon(
                onPressed: _busy ? null : _changePhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_photoPath == null ? 'Add photo' : 'Change photo'),
              ),
              if (_photoPath != null)
                TextButton(
                  onPressed: _busy ? null : _removePhoto,
                  child: const Text('Remove', style: TextStyle(color: red)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: darkPurple,
        fontSize: 15,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _readOnlyField(String label, String value, IconData icon) {
    return InputDecorator(
      decoration: _decoration(label, icon).copyWith(
        fillColor: lavender,
        suffixIcon: const Icon(Icons.lock_outline, color: muted, size: 17),
      ),
      child: Text(
        value.isEmpty ? 'Not available' : value,
        style: const TextStyle(color: darkPurple),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: purple),
      filled: true,
      fillColor: Colors.white,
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
        borderSide: const BorderSide(color: purple),
      ),
    );
  }
}
