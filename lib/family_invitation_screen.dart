import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'caregiver_session.dart';
import 'language_service.dart';

class FamilyInvitationScreen extends StatefulWidget {
  const FamilyInvitationScreen({super.key});

  @override
  State<FamilyInvitationScreen> createState() => _FamilyInvitationScreenState();
}

class _FamilyInvitationScreenState extends State<FamilyInvitationScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const green = Color(0xFF009688);

  static final _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _relationshipController = TextEditingController();

  bool _isLoading = false;

  String? _invitationId;
  String? _invitationCode;
  DateTime? _expiresAt;

  final Map<String, bool> _permissions = {
    'viewPatientProfile': true,
    'viewPeople': false,
    'viewLocation': false,
    'voiceNotes': false,
    'viewAlerts': true,
    'viewPatientInfo': false,
    'sendEmergency': true,
  };

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';

  bool get isPrimaryCaregiver => CaregiverSession.isPrimaryCaregiver;

  String t(String english, String arabic) => isArabic ? arabic : english;
  Future<void> _createInvitation() async {
    if (!isPrimaryCaregiver || _isLoading || _invitationCode != null) {
      return;
    }

    if (_formKey.currentState?.validate() != true) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await _functions
          .httpsCallable('createFamilyInvitation')
          .call({
            'invitedEmail': _emailController.text.trim().toLowerCase(),
            'relationshipToPatient': _relationshipController.text.trim(),
            'permissions': {..._permissions, 'sendEmergency': true},
          });

      final data = result.data;

      if (data is! Map ||
          data['success'] != true ||
          data['invitationId'] is! String ||
          data['invitationCode'] is! String ||
          data['expiresAt'] is! String) {
        throw Exception('invalid-invitation-response');
      }

      final invitationId = data['invitationId'] as String;
      final invitationCode = data['invitationCode'] as String;
      final expiresAt = DateTime.tryParse(data['expiresAt'] as String);

      if (invitationId.isEmpty ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(invitationCode) ||
          expiresAt == null) {
        throw Exception('invalid-invitation-data');
      }

      if (!mounted) return;

      setState(() {
        _invitationId = invitationId;
        _invitationCode = invitationCode;
        _expiresAt = expiresAt.toLocal();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('Invitation created successfully', 'تم إنشاء الدعوة بنجاح'),
          ),
          backgroundColor: green,
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;

      String message;

      switch (e.code) {
        case 'permission-denied':
          message = t(
            'You do not have permission',
            'ليس لديك صلاحية لإنشاء الدعوة',
          );
          break;

        case 'unauthenticated':
          message = t('Please log in again', 'يرجى تسجيل الدخول مرة أخرى');
          break;

        case 'invalid-argument':
          message = t(
            'Please check the invitation details',
            'يرجى التحقق من بيانات الدعوة',
          );
          break;

        default:
          message = t('Unable to create invitation', 'تعذر إنشاء الدعوة');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Something went wrong', 'حدث خطأ غير متوقع')),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: purple),
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(color: subtitle),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: purple, width: 1.5),
      ),
    );
  }

  Widget _permissionTile(
    String key,
    IconData icon,
    String english,
    String arabic,
  ) {
    final isEmergency = key == 'sendEmergency';

    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      secondary: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: lavender,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: purple, size: 21),
      ),
      title: Text(
        t(english, arabic),
        style: const TextStyle(color: darkPurple, fontSize: 14),
      ),
      value: isEmergency || _permissions[key] == true,
      activeThumbColor: Colors.white,
      activeTrackColor: green,
      onChanged: isEmergency || _isLoading || _invitationCode != null
          ? null
          : (value) {
              setState(() {
                _permissions[key] = value;
              });
            },
    );
  }

  Widget _buildInvitationForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Invite family member', 'دعوة فرد من العائلة'),
            style: const TextStyle(
              color: darkPurple,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'Enter their details and choose what they can access.',
              'أدخل بيانات فرد العائلة وحدد صلاحيات الوصول.',
            ),
            style: const TextStyle(color: subtitle, fontSize: 14),
          ),
          const SizedBox(height: 24),

          TextFormField(
            controller: _emailController,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            maxLength: 254,
            decoration: _inputDecoration(
              t('Email address', 'البريد الإلكتروني'),
              Icons.email_outlined,
            ),
            validator: (value) {
              final email = value?.trim() ?? '';

              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                return t(
                  'Enter a valid email address',
                  'أدخل بريداً إلكترونياً صالحاً',
                );
              }

              return null;
            },
          ),

          const SizedBox(height: 12),

          TextFormField(
            controller: _relationshipController,
            enabled: !_isLoading,
            maxLength: 100,
            decoration: _inputDecoration(
              t('Relationship to patient', 'صلة القرابة بالمريض'),
              Icons.people_outline,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return t('Enter the relationship', 'أدخل صلة القرابة');
              }

              return null;
            },
          ),

          const SizedBox(height: 20),

          Text(
            t('Access permissions', 'صلاحيات الوصول'),
            style: const TextStyle(
              color: darkPurple,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _permissionTile(
                  'viewPatientProfile',
                  Icons.person_outline,
                  'Patient profile',
                  'الملف الشخصي للمريض',
                ),
                _permissionTile(
                  'viewPeople',
                  Icons.people_outline,
                  'People & memories',
                  'الأشخاص والذكريات',
                ),
                _permissionTile(
                  'viewLocation',
                  Icons.location_on_outlined,
                  'Location',
                  'الموقع',
                ),
                _permissionTile(
                  'voiceNotes',
                  Icons.volume_up_outlined,
                  'Voice notes',
                  'الملاحظات الصوتية',
                ),
                _permissionTile(
                  'viewAlerts',
                  Icons.notifications_none,
                  'Alerts',
                  'التنبيهات',
                ),
                _permissionTile(
                  'sendEmergency',
                  Icons.bolt,
                  'Emergency',
                  'الطوارئ',
                ),
                _permissionTile(
                  'viewPatientInfo',
                  Icons.description_outlined,
                  'Patient info',
                  'معلومات المريض',
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _createInvitation,
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: purple,
                      ),
                    )
                  : const Icon(Icons.person_add_outlined),
              label: Text(
                _isLoading
                    ? t('Creating...', 'جارٍ الإنشاء...')
                    : t('Generate invitation', 'إنشاء الدعوة'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyInvitationCode() async {
    final code = _invitationCode;

    if (code == null || _isLoading) return;

    try {
      await Clipboard.setData(ClipboardData(text: code));

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Invitation code copied', 'تم نسخ كود الدعوة')),
          backgroundColor: green,
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Unable to copy code', 'تعذر نسخ الكود')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildInvitationResult() {
    final expiresAt = _expiresAt;

    final formattedExpiry = expiresAt == null
        ? ''
        : '${MaterialLocalizations.of(context).formatFullDate(expiresAt)}'
              ' - '
              '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(expiresAt))}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 20),

        Container(
          width: 85,
          height: 85,
          decoration: BoxDecoration(
            color: green.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_circle_outline, color: green, size: 50),
        ),

        const SizedBox(height: 20),

        Text(
          t('Invitation created!', 'تم إنشاء الدعوة!'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: darkPurple,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 10),

        Text(
          t(
            'Share this code securely with the invited family member.',
            'شارك هذا الكود بشكل آمن مع فرد العائلة المدعو.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: subtitle, fontSize: 14),
        ),

        const SizedBox(height: 24),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Invited email', 'البريد الإلكتروني المدعو'),
                style: const TextStyle(color: subtitle),
              ),

              const SizedBox(height: 6),

              Text(
                _emailController.text.trim().toLowerCase(),
                style: const TextStyle(
                  color: darkPurple,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const Divider(height: 30),

              Text(
                t('Invitation code', 'كود الدعوة'),
                style: const TextStyle(color: subtitle),
              ),

              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: lavender,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  _invitationCode ?? '',
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: purple,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _copyInvitationCode,
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(t('Copy code', 'نسخ الكود')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: purple,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const Divider(height: 30),

              Row(
                children: [
                  const Icon(Icons.schedule, color: purple, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${t('Expires at', 'تنتهي الصلاحية في')}: '
                      '$formattedExpiry',
                      style: const TextStyle(color: darkPurple, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: lavender,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.security_outlined, color: purple),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t(
                    'This invitation is valid for 24 hours, '
                        'can only be used once, and is linked '
                        'to the invited email address.',
                    'هذه الدعوة صالحة لمدة 24 ساعة، '
                        'وتستخدم مرة واحدة فقط، '
                        'وهي مرتبطة بالبريد الإلكتروني المدعو.',
                  ),
                  style: const TextStyle(
                    color: darkPurple,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _isLoading ? null : _revokeInvitation,
            icon: const Icon(Icons.cancel_outlined),
            label: Text(
              _isLoading
                  ? t('Please wait...', 'يرجى الانتظار...')
                  : t('Revoke invitation', 'إلغاء الدعوة'),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _revokeInvitation() async {
    final invitationId = _invitationId;

    if (!isPrimaryCaregiver || invitationId == null || _isLoading) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('Revoke invitation?', 'إلغاء الدعوة؟')),
        content: Text(
          t(
            'This invitation code will no longer be valid.',
            'لن يكون كود الدعوة صالحاً للاستخدام بعد الإلغاء.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('Cancel', 'رجوع')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              t('Revoke', 'إلغاء الدعوة'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (!mounted ||
        confirmed != true ||
        _isLoading ||
        _invitationId != invitationId) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await _functions
          .httpsCallable('revokeFamilyInvitation')
          .call({'invitationId': invitationId});

      final data = result.data;

      if (data is! Map || data['success'] != true) {
        throw Exception('invitation-revoke-failed');
      }

      if (!mounted) return;

      setState(() {
        _invitationId = null;
        _invitationCode = null;
        _expiresAt = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('Invitation revoked successfully', 'تم إلغاء الدعوة بنجاح'),
          ),
          backgroundColor: green,
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;

      final message = e.code == 'failed-precondition'
          ? t(
              'This invitation can no longer be revoked',
              'لم يعد بالإمكان إلغاء هذه الدعوة',
            )
          : t('Unable to revoke invitation', 'تعذر إلغاء الدعوة');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Unable to revoke invitation', 'تعذر إلغاء الدعوة')),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _relationshipController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: darkPurple,
        title: Text(
          t('Family Invitation', 'دعوة فرد من العائلة'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: !isPrimaryCaregiver
            ? Center(child: Text(t('Access restricted', 'الوصول غير مسموح')))
            : PopScope(
                canPop: !_isLoading,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: _invitationCode == null
                      ? _buildInvitationForm()
                      : _buildInvitationResult(),
                ),
              ),
      ),
    );
  }
}
