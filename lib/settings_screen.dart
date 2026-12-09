import 'package:flutter/material.dart';

import 'language_service.dart';
import 'l10n/app_localizations.dart';
import 'session_service.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'caregiver_session.dart';
import 'device_info_screen.dart';
import 'family_access_screen.dart';
import 'voice_screen.dart';
import 'main.dart';
import 'patient_info_screen.dart';
import 'settings_detail_screens.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onHomePressed;

  const SettingsScreen({super.key, required this.onHomePressed});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const red = Color(0xFFC85A65);

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';
  bool requireFaceId = false;

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.settings,
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          AppLocalizations.of(context)!.settingsDescription,
                          style: TextStyle(color: subtitle, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              _languageCard(),

              const SizedBox(height: 16),

              _profileCard(),

              const SizedBox(height: 16),

              _mainSettingCard(
                icon: Icons.memory_outlined,
                title: AppLocalizations.of(context)!.deviceInformation,
                description: AppLocalizations.of(context)!
                    .deviceInformationDescription,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DeviceInfoScreen()),
                  );
                },
              ),

              const SizedBox(height: 12),

              _mainSettingCard(
                icon: Icons.people_outline,
                title: AppLocalizations.of(context)!.familyAccess,
                description: AppLocalizations.of(context)!
                    .familyAccessDescription,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const FamilyAccessScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 25),

              _voiceCard(),

              const SizedBox(height: 2),

              _settingsGroup(),

              const SizedBox(height: 20),

              _faceIdCard(),

              const SizedBox(height: 25),

              // Logout
              Center(
                child: TextButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout, color: red, size: 24),
                  label: Text(
                    AppLocalizations.of(context)!.logOut,
                    style: TextStyle(
                      color: red,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              const Center(
                child: Text(
                  'MemorEye prototype · v0.1.0',
                  style: TextStyle(color: subtitle, fontSize: 12),
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // Language selection
  Widget _languageCard() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.appLanguage,
            style: TextStyle(
              color: darkPurple,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            AppLocalizations.of(context)!.languageDescription,
            style: TextStyle(color: subtitle, fontSize: 12),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: _languageButton(
                  AppLocalizations.of(context)!.english,
                  !isArabic,
                  () async {
                    await LanguageService.changeLanguage('en');
                    if (!mounted) return;
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _languageButton(
                  AppLocalizations.of(context)!.arabic,
                  isArabic,
                  () async {
                    await LanguageService.changeLanguage('ar');
                    if (!mounted) return;
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _languageButton(String title, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? purple : Colors.white,
          border: Border.all(
            color: selected ? purple : borderColor,
            width: 1.3,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: selected ? Colors.white : purple,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // Profile
  Widget _profileCard() {
    final caregiverName =
        CaregiverSession.caregiverName ??
        FirebaseAuth.instance.currentUser?.displayName ??
        (isArabic ? 'مقدم الرعاية' : 'Caregiver');

    final role = CaregiverSession.caregiverRole;

    final roleName = role == 'primary'
        ? (isArabic ? 'مقدم الرعاية الرئيسي' : 'Primary Caregiver')
        : role == 'family'
        ? (isArabic ? 'فرد من العائلة' : 'Family Member')
        : (isArabic ? 'مقدم رعاية' : 'Caregiver');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: lavender,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person, color: purple, size: 35),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  caregiverName,
                  style: const TextStyle(
                    color: darkPurple,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  roleName,
                  style: const TextStyle(color: subtitle, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Device and family cards
  Widget _mainSettingCard({
    required IconData icon,
    required String title,
    required String description,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap ?? () => showMessage('$title will be added later.'),
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Row(
          children: [
            _iconBox(icon),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF80758F),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF80758F), size: 25),
          ],
        ),
      ),
    );
  }

  // Voice
  Widget _voiceCard() {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const VoiceScreen()),
        );
      },
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: lavender,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            const Icon(Icons.mic_none, color: purple, size: 29),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context)!.voice,
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    AppLocalizations.of(context)!.voiceDescription,
                    style: TextStyle(color: subtitle, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: purple, size: 25),
          ],
        ),
      ),
    );
  }

  // Settings list
  Widget _settingsGroup() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _settingRow(
            Icons.person_outline,
            AppLocalizations.of(context)!.accountSettings,
            CaregiverSession.caregiverName ?? '',
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AccountSettingsScreen(),
                ),
              );
            },
          ),
          if (CaregiverSession.canViewPatientInfo) ...[
            _settingDivider(),
            _settingRow(
              Icons.favorite_border,
              AppLocalizations.of(context)!.patientSettings,
              AppLocalizations.of(context)!.patientDescription,
              () {
                if (!CaregiverSession.canViewPatientInfo) {
                  showMessage(
                    isArabic ? 'ليس لديك صلاحية عرض معلومات المريض.' : 'You do not have permission to view patient information.',
                  );
                  return;
                }

                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PatientInfoScreen()),
                );
              },
            ),
          ],
          _settingDivider(),
          _settingRow(
            Icons.notifications_none,
            AppLocalizations.of(context)!.notificationSettings,
            AppLocalizations.of(context)!.notificationDescription,
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationSettingsScreen(),
                ),
              );
            },
          ),
          _settingDivider(),
          _settingRow(
            Icons.shield_outlined,
            AppLocalizations.of(context)!.privacySecurity,
            AppLocalizations.of(context)!.privacyDescription,
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PrivacySecurityScreen(),
                ),
              );
            },
          ),
          _settingDivider(),
          _settingRow(
            Icons.phone_iphone,
            AppLocalizations.of(context)!.deviceSettings,
            AppLocalizations.of(context)!.deviceDescription,
            () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DeviceInfoScreen()),
              );
            },
          ),
        ],
      ), // Column
    ); // Container
  }

  Widget _settingRow(
    IconData icon,
    String title,
    String description,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            _iconBox(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF80758F),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF80758F), size: 24),
          ],
        ),
      ),
    );
  }

  Widget _settingDivider() {
    return const Divider(color: borderColor, height: 1, thickness: 1);
  }

  // Face ID
  Widget _faceIdCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, color: purple, size: 25),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.faceId,
                  style: TextStyle(
                    color: darkPurple,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context)!.faceIdDescription,
                  style: TextStyle(color: subtitle, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch(
            value: requireFaceId,
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF009688),
            onChanged: (value) {
              showMessage(
                isArabic
                    ? 'المصادقة البيومترية غير مفعّلة بعد. ستتوفر بعد إضافة تكامل آمن.'
                    : 'Biometric authentication is not implemented yet.',
              );
            },
          ),
        ],
      ),
    );
  }

  // Logout
  Future<void> _logout() async {
    try {
      await SessionService.logout();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const WelcomeScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      showMessage('Could not log out. Please try again.');
    }
  }

  Widget _iconBox(IconData icon) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: purple, size: 24),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor, width: 1.2),
      borderRadius: BorderRadius.circular(22),
    );
  }
}
