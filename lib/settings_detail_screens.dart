import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'caregiver_profile_service.dart';
import 'caregiver_session.dart';
import 'language_service.dart';

const _purple = Color(0xFF6546A6);
const _darkPurple = Color(0xFF28223A);
const _lavender = Color(0xFFF0EAF9);
const _border = Color(0xFFE7E1F0);
const _muted = Color(0xFF80758F);

bool _isArabic() => LanguageService.currentLocale.value.languageCode == 'ar';

class _SettingsPage extends StatelessWidget {
  final String title;
  final Widget child;
  const _SettingsPage({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      backgroundColor: Colors.white,
      foregroundColor: _purple,
      elevation: 0,
      title: Text(
        title,
        style: const TextStyle(color: _darkPurple, fontWeight: FontWeight.bold),
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    ),
  );
}

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({super.key});
  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  late final TextEditingController _name;
  bool _saving = false;
  String get _title => _isArabic() ? 'إعدادات الحساب' : 'Account settings';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: CaregiverSession.caregiverName ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    final name = _name.text.trim();
    if (user == null || name.isEmpty) return;
    setState(() => _saving = true);
    try {
      final result = await CaregiverProfileService.updateProfile(
        uid: user.uid,
        fields: {'fullName': name},
      );

      if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
          CaregiverSession.caregiverId != user.uid) {
        return;
      }

      CaregiverSession.caregiverName = result['fullName'] as String;
      CaregiverSession.caregiverName = name;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic() ? 'تم تحديث الاسم' : 'Name updated successfully',
          ),
        ),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final message = e.code == 'permission-denied'
          ? (_isArabic()
                ? 'لا توجد صلاحية لتعديل بيانات الحساب. تواصلي مع مسؤول قاعدة البيانات.'
                : 'You do not have permission to update this profile. Contact the database administrator.')
          : (_isArabic()
                ? 'تعذر تحديث الحساب. حاولي مرة أخرى.'
                : 'Could not update the account. Please try again.');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic()
                ? 'تعذر تحديث الحساب.'
                : 'Could not update the account.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: _title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _infoCard(
          _isArabic() ? 'البريد الإلكتروني' : 'Email address',
          CaregiverSession.caregiverEmail ??
              FirebaseAuth.instance.currentUser?.email ??
              '—',
        ),
        const SizedBox(height: 16),
        _fieldLabel(_isArabic() ? 'الاسم الكامل' : 'Full name'),
        TextField(
          controller: _name,
          decoration: _inputDecoration(
            _isArabic() ? 'أدخلي الاسم' : 'Enter your name',
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: _purple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_isArabic() ? 'حفظ التغييرات' : 'Save changes'),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isArabic()
              ? 'تغيير البريد الإلكتروني وكلمة المرور متاح من خلال إجراءات الحساب الآمنة.'
              : 'Email and password changes should be completed through the secure account recovery flows.',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _fall = true,
      _stranger = true,
      _location = true,
      _device = true,
      _quiet = false;
  TimeOfDay _quietStart = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay _quietEnd = const TimeOfDay(hour: 7, minute: 0);
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _fall = p.getBool('pref_fall_alerts') ?? true;
      _stranger = p.getBool('pref_stranger_alerts') ?? true;
      _location = p.getBool('pref_location_alerts') ?? true;
      _device = p.getBool('pref_device_alerts') ?? true;
      _quiet = p.getBool('pref_quiet_hours') ?? false;
      _quietStart = _parseTime(
        p.getString('pref_quiet_start'),
        const TimeOfDay(hour: 22, minute: 0),
      );
      _quietEnd = _parseTime(
        p.getString('pref_quiet_end'),
        const TimeOfDay(hour: 7, minute: 0),
      );
      _loaded = true;
    });
  }

  TimeOfDay _parseTime(String? value, TimeOfDay fallback) {
    if (value == null) return fallback;
    final parts = value.split(':');
    if (parts.length != 2) return fallback;
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? fallback.hour,
      minute: int.tryParse(parts[1]) ?? fallback.minute,
    );
  }

  String _timeText(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('pref_fall_alerts', _fall);
    await p.setBool('pref_stranger_alerts', _stranger);
    await p.setBool('pref_location_alerts', _location);
    await p.setBool('pref_device_alerts', _device);
    await p.setBool('pref_quiet_hours', _quiet);
    await p.setString('pref_quiet_start', _timeText(_quietStart));
    await p.setString('pref_quiet_end', _timeText(_quietEnd));
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _quietStart : _quietEnd,
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _quietStart = picked;
      } else {
        _quietEnd = picked;
      }
    });
    await _persist();
  }

  Widget _toggle(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    activeThumbColor: Colors.white,
    activeTrackColor: _purple,
    title: Text(
      title,
      style: const TextStyle(color: _darkPurple, fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: _muted, fontSize: 12),
    ),
    value: value,
    onChanged: (v) {
      setState(() => onChanged(v));
      _persist();
    },
  );

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: _isArabic() ? 'إعدادات الإشعارات' : 'Notification settings',
    child: !_loaded
        ? const Center(child: CircularProgressIndicator(color: _purple))
        : Column(
            children: [
              _toggle(
                _isArabic() ? 'اكتشاف السقوط' : 'Fall detection',
                _isArabic()
                    ? 'تنبيهات عند اكتشاف سقوط'
                    : 'Alerts when a fall is detected',
                _fall,
                (v) => _fall = v,
              ),
              _toggle(
                _isArabic() ? 'اكتشاف الأشخاص الغرباء' : 'Stranger detection',
                _isArabic()
                    ? 'تنبيهات عند اكتشاف شخص غير معروف'
                    : 'Alerts when an unknown person is detected',
                _stranger,
                (v) => _stranger = v,
              ),
              _toggle(
                _isArabic() ? 'تنبيهات الموقع' : 'Location alerts',
                _isArabic()
                    ? 'تنبيهات مغادرة أو دخول المنطقة الآمنة'
                    : 'Safe-zone entry and exit alerts',
                _location,
                (v) => _location = v,
              ),
              _toggle(
                _isArabic() ? 'تنبيهات الجهاز' : 'Device alerts',
                _isArabic()
                    ? 'تنبيهات البطارية والاتصال'
                    : 'Battery and connection alerts',
                _device,
                (v) => _device = v,
              ),
              const Divider(color: _border),
              _toggle(
                _isArabic() ? 'ساعات الهدوء' : 'Quiet hours',
                _isArabic()
                    ? 'إيقاف التنبيهات غير الطارئة خلال فترة محددة'
                    : 'Silence non-emergency alerts during selected hours',
                _quiet,
                (v) => _quiet = v,
              ),
              if (_quiet) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_isArabic() ? 'من' : 'Start'),
                  trailing: TextButton(
                    onPressed: () => _pickTime(true),
                    child: Text(_timeText(_quietStart)),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_isArabic() ? 'إلى' : 'End'),
                  trailing: TextButton(
                    onPressed: () => _pickTime(false),
                    child: Text(_timeText(_quietEnd)),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _isArabic()
                    ? 'هذه التفضيلات محفوظة على هذا الجهاز حالياً. لا تتحكم بعد بإرسال إشعارات فعلية من خدمات الخلفية.'
                    : 'These preferences are currently stored on this device. They do not yet control push notifications from a backend service.',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
  );
}

class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  Future<void> _sendReset(BuildContext context) async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null || email.isEmpty) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic()
                ? 'تم إرسال رابط إعادة تعيين كلمة المرور إلى بريدك.'
                : 'Password reset link sent to your email.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.message ??
                (_isArabic()
                    ? 'تعذر إرسال الرابط.'
                    : 'Could not send the reset link.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: _isArabic() ? 'الخصوصية والأمان' : 'Privacy & security',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _infoCard(
          _isArabic() ? 'الحساب الحالي' : 'Current account',
          FirebaseAuth.instance.currentUser?.email ?? '—',
        ),
        const SizedBox(height: 18),
        ListTile(
          leading: const Icon(Icons.password, color: _purple),
          title: Text(
            _isArabic() ? 'إعادة تعيين كلمة المرور' : 'Reset password',
          ),
          subtitle: Text(
            _isArabic()
                ? 'إرسال رابط آمن إلى بريد الحساب'
                : 'Send a secure reset link to your account email',
          ),
          onTap: () => _sendReset(context),
        ),
        const Divider(color: _border),
        const ListTile(
          leading: Icon(Icons.fingerprint, color: _purple),
          title: Text('Biometric authentication'),
          subtitle: Text(
            'Not enabled yet. A real biometric integration is required before this can protect the app.',
          ),
        ),
        const Divider(color: _border),
        ListTile(
          leading: const Icon(Icons.verified_user_outlined, color: _purple),
          title: Text(_isArabic() ? 'صلاحيات الوصول' : 'Access permissions'),
          subtitle: Text(
            _isArabic()
                ? 'تُدار صلاحيات المريض من خلال دور الحساب وقواعد قاعدة البيانات.'
                : 'Patient access is governed by account roles and database security rules.',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _isArabic()
              ? 'لا تشاركي بيانات الدخول. استخدمي جهازاً موثوقاً وسجّلي الخروج عند استخدام جهاز مشترك.'
              : 'Do not share sign-in credentials. Use a trusted device and sign out on shared devices.',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ],
    ),
  );
}

Widget _fieldLabel(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    text,
    style: const TextStyle(color: _darkPurple, fontWeight: FontWeight.bold),
  ),
);
InputDecoration _inputDecoration(String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: const Color(0xFFFAF9FC),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _border),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _purple),
  ),
);
Widget _infoCard(String title, String value) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: _lavender,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: _border),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(color: _muted, fontSize: 12)),
      const SizedBox(height: 6),
      Text(
        value,
        style: const TextStyle(color: _darkPurple, fontWeight: FontWeight.w600),
      ),
    ],
  ),
);
