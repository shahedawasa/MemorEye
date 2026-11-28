import 'package:flutter/material.dart';

import 'caregiver_session.dart';
import 'language_service.dart';

class FamilyAccessScreen extends StatefulWidget {
  const FamilyAccessScreen({super.key});

  @override
  State<FamilyAccessScreen> createState() => _FamilyAccessScreenState();
}

class _FamilyAccessScreenState extends State<FamilyAccessScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const green = Color(0xFF009688);
  bool get isPrimaryCaregiver => CaregiverSession.caregiverRole == 'primary';

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';

  late final List<FamilyMember> familyMembers = [
    FamilyMember(
      name: 'Michael Mitchell',
      email: 'michael@mitchell.com',
      initials: 'MM',
      permissions: {
        'profile': true,
        'people': true,
        'location': true,
        'voice': false,
        'alerts': true,
        'emergency': true,
        'patientInfo': false,
      },
    ),
    FamilyMember(
      name: 'Emma Mitchell',
      email: 'emma@mitchell.com',
      initials: 'EM',
      permissions: {
        'profile': true,
        'people': false,
        'location': true,
        'voice': false,
        'alerts': true,
        'emergency': true,
        'patientInfo': false,
      },
    ),
  ];

  String get primaryName =>
      CaregiverSession.caregiverName ??
      (isArabic ? 'مقدم الرعاية الرئيسي' : 'Primary Caregiver');

  String get primaryEmail => CaregiverSession.caregiverEmail ?? '';

  String get patientName =>
      CaregiverSession.patientData?['fullName']?.toString() ??
      (isArabic ? 'المريض' : 'Patient');

  String t(String english, String arabic) => isArabic ? arabic : english;

  void _showPermissions(FamilyMember member) {
    if (!isPrimaryCaregiver) return;
    final permissionLabels = [
      (
        'profile',
        Icons.person_outline,
        'Patient profile',
        'الملف الشخصي للمريض',
      ),
      (
        'people',
        Icons.people_outline,
        'People & memories',
        'الأشخاص والذكريات',
      ),
      ('location', Icons.location_on_outlined, 'Location', 'الموقع'),
      ('voice', Icons.volume_up_outlined, 'Voice notes', 'الملاحظات الصوتية'),
      ('alerts', Icons.notifications_none, 'Alerts', 'التنبيهات'),
      ('emergency', Icons.bolt, 'Emergency', 'الطوارئ'),
      (
        'patientInfo',
        Icons.description_outlined,
        'Patient info',
        'معلومات المريض',
      ),
    ];

    final temporaryPermissions = Map<String, bool>.from(member.permissions);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 15),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        t('Manage permissions', 'إدارة الصلاحيات'),
                        style: const TextStyle(
                          color: darkPurple,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${member.name} · ${t('Family member (role cannot be changed)', 'فرد من العائلة (لا يمكن تغيير الدور)')}',
                        style: const TextStyle(color: subtitle, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 15),

                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: permissionLabels.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: borderColor),
                        itemBuilder: (context, index) {
                          final item = permissionLabels[index];
                          final key = item.$1;
                          final isEmergency = key == 'emergency';

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: lavender,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(item.$2, color: purple, size: 21),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    t(item.$3, item.$4),
                                    style: const TextStyle(
                                      color: darkPurple,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Switch(
                                  value: isEmergency
                                      ? true
                                      : temporaryPermissions[key] ?? false,
                                  activeThumbColor: Colors.white,
                                  activeTrackColor: green,
                                  onChanged: isEmergency
                                      ? null
                                      : (value) {
                                          setSheetState(() {
                                            temporaryPermissions[key] = value;
                                          });
                                        },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: purple,
                              side: const BorderSide(color: borderColor),
                              minimumSize: const Size(0, 50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            child: Text(t('Cancel', 'إلغاء')),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              setState(() {
                                member.permissions = temporaryPermissions;
                                member.permissions['emergency'] = true;
                              });
                              Navigator.pop(sheetContext);
                            },
                            icon: const Icon(Icons.check, size: 18),
                            label: Text(t('Save', 'حفظ')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: purple,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size(0, 50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _removeMember(FamilyMember member) async {
    if (!isPrimaryCaregiver) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Remove family member?', 'إزالة فرد العائلة؟')),
        content: Text(
          t(
            'Are you sure you want to remove ${member.name}?',
            'هل أنت متأكد من إزالة ${member.name}؟',
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('Cancel', 'إلغاء')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              t('Remove', 'إزالة'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        familyMembers.remove(member);
      });
    }
  }

  Widget _memberCard(FamilyMember member) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(member.initials, isPrimary: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      member.email,
                      style: const TextStyle(color: subtitle, fontSize: 11),
                    ),
                  ],
                ),
              ),
              _roleBadge(t('Family', 'العائلة')),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            _permissionSummary(member),
            style: const TextStyle(
              color: darkPurple,
              fontSize: 11,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: _memberAction(
                  title: t('Permissions', 'الصلاحيات'),
                  icon: Icons.tune,
                  filled: true,
                  onTap: () => _showPermissions(member),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _memberAction(
                  title: t('Remove', 'إزالة'),
                  icon: Icons.person_remove_outlined,
                  onTap: () => _removeMember(member),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _permissionSummary(FamilyMember member) {
    final labels = <String>[];

    if (member.permissions['profile'] == true) {
      labels.add(t('Patient profile', 'ملف المريض'));
    }
    if (member.permissions['location'] == true) {
      labels.add(t('Location', 'الموقع'));
    }
    if (member.permissions['people'] == true) {
      labels.add(t('People & memories', 'الأشخاص والذكريات'));
    }
    if (member.permissions['alerts'] == true) {
      labels.add(t('Alerts', 'التنبيهات'));
    }

    return labels.join(' · ');
  }

  Widget _primaryCard() {
    final initials = primaryName
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isNotEmpty ? part[0] : '')
        .join()
        .toUpperCase();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(initials, isPrimary: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primaryName,
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (primaryEmail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        primaryEmail,
                        style: const TextStyle(color: subtitle, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
              _roleBadge('Primary'),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            t(
              'Full access · manages device and family',
              'صلاحيات كاملة · إدارة الجهاز والعائلة',
            ),
            style: const TextStyle(color: darkPurple, fontSize: 11),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(Icons.lock_outline, color: subtitle, size: 14),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t(
                    'Protected · cannot be modified or removed',
                    'حساب محمي · لا يمكن تعديله أو إزالته',
                  ),
                  style: const TextStyle(color: subtitle, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _avatar(String initials, {required bool isPrimary}) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isPrimary ? purple : lavender,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: isPrimary ? Colors.white : purple,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _roleBadge(String role) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        role,
        style: const TextStyle(
          color: purple,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _memberAction({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return SizedBox(
      height: 46,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 17),
        label: Text(
          title,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: filled ? lavender : Colors.white,
          foregroundColor: purple,
          side: BorderSide(color: filled ? lavender : borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 5),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor, width: 1.2),
      borderRadius: BorderRadius.circular(20),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isPrimaryCaregiver) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: darkPurple),
            onPressed: () => Navigator.pop(context),
            tooltip: t('Back', 'رجوع'),
          ),
          title: Text(
            t('Family Access', 'إدارة وصول العائلة'),
            style: const TextStyle(
              color: darkPurple,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, color: purple, size: 55),
                  const SizedBox(height: 16),
                  Text(
                    t('Access restricted', 'الوصول غير مسموح'),
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t(
                      'Only the Primary Caregiver can manage family members.',
                      'فقط مقدم الرعاية الرئيسي يستطيع إدارة أفراد العائلة.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: subtitle, fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: purple,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(t('Go back', 'رجوع')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: darkPurple),
          onPressed: () => Navigator.pop(context),
          tooltip: t('Back', 'رجوع'),
        ),
        title: Text(
          t('Family Access', 'إدارة وصول العائلة'),
          style: const TextStyle(
            color: darkPurple,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _primaryCard(),
              const SizedBox(height: 14),

              ...familyMembers.map(
                (member) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _memberCard(member),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FamilyMember {
  final String name;
  final String email;
  final String initials;
  Map<String, bool> permissions;

  FamilyMember({
    required this.name,
    required this.email,
    required this.initials,
    required this.permissions,
  });
}
