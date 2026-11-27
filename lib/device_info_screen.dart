import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:share_plus/share_plus.dart';

import 'caregiver_session.dart';
import 'language_service.dart';

class DeviceInfoScreen extends StatelessWidget {
  const DeviceInfoScreen({super.key});

  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  bool get isPrimaryCaregiver => CaregiverSession.caregiverRole == 'primary';

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';

  Future<QueryDocumentSnapshot<Map<String, dynamic>>?> _getDevice() async {
    final patientId = CaregiverSession.patientId;

    if (patientId == null || patientId.isEmpty) {
      return null;
    }

    final result = await FirebaseFirestore.instance
        .collection('devices')
        .where('patientId', isEqualTo: patientId)
        .limit(1)
        .get();

    if (result.docs.isEmpty) return null;

    return result.docs.first;
  }

  void _copyId(BuildContext context, String deviceId) {
    if (!isPrimaryCaregiver) return;
    Clipboard.setData(ClipboardData(text: deviceId));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isArabic ? 'تم نسخ رقم الجهاز' : 'Device ID copied'),
        backgroundColor: purple,
      ),
    );
  }

  Future<void> _shareId(String deviceId) async {
    if (!isPrimaryCaregiver) return;
    final patientName = CaregiverSession.patientData?['fullName'] ?? 'Patient';

    final text = isArabic
        ? 'رقم جهاز MemorEye الخاص بـ $patientName:\n$deviceId'
        : 'MemorEye Device ID for $patientName:\n$deviceId';

    await SharePlus.instance.share(ShareParams(text: text));
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor, width: 1.2),
      borderRadius: BorderRadius.circular(20),
    );
  }

  Widget _infoRow(String title, String value, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: subtitle, fontSize: 13),
              ),
            ),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: darkPurple,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 5),
              const Icon(Icons.chevron_right, color: subtitle, size: 20),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return Expanded(
      child: SizedBox(
        height: 50,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: filled ? purple : Colors.white,
            foregroundColor: filled ? Colors.white : purple,
            side: BorderSide(color: filled ? purple : borderColor),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!isPrimaryCaregiver) {
      return Scaffold(
        backgroundColor: Colors.white,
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
                    isArabic ? 'الوصول غير مسموح' : 'Access restricted',
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isArabic
                        ? 'فقط مقدم الرعاية الرئيسي يستطيع الوصول إلى معلومات الجهاز.'
                        : 'Only the Primary Caregiver can access device information.',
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
                    child: Text(isArabic ? 'رجوع' : 'Go back'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final patientName =
        CaregiverSession.patientData?['fullName']?.toString() ??
        (isArabic ? 'المريض' : 'Patient');

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: FutureBuilder<QueryDocumentSnapshot<Map<String, dynamic>>?>(
          future: _getDevice(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: purple),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(25),
                  child: Text(
                    isArabic ? 'تعذر تحميل معلومات الجهاز. حاولي مرة أخرى.' : 'Could not load device information. Please try again.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: subtitle),
                  ),
                ),
              );
            }

            final device = snapshot.data;

            if (device == null) {
              return _emptyDevice(context);
            }

            final deviceId = device.id;
            final connectionStatus =
                (device.data()['connectionStatus'] ?? 'unknown')
                    .toString()
                    .toLowerCase();

            final isConnected = connectionStatus == 'connected';

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back, color: purple),
                        style: IconButton.styleFrom(
                          side: const BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isArabic
                                  ? 'معلومات الجهاز'
                                  : 'Device Information',
                              style: const TextStyle(
                                color: darkPurple,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isArabic
                                  ? 'نظارة MemorEye الخاصة بـ $patientName'
                                  : "$patientName's MemorEye glasses",
                              style: const TextStyle(
                                color: subtitle,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Device ID card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(
                      color: lavender,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isArabic ? 'رقم الجهاز' : 'DEVICE ID',
                          style: const TextStyle(
                            color: purple,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: SelectableText(
                            deviceId,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: purple,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isArabic
                              ? 'شاركي هذا الرقم مع أفراد العائلة الموثوقين فقط لربط حساباتهم بالجهاز.'
                              : 'Share this ID only with trusted family members. They enter it when creating their account to link to $patientName.',
                          style: const TextStyle(
                            color: purple,
                            fontSize: 11,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Copy and Share
                  Row(
                    children: [
                      _actionButton(
                        title: isArabic ? 'نسخ الرقم' : 'Copy ID',
                        icon: Icons.copy_outlined,
                        onTap: () => _copyId(context, deviceId),
                      ),
                      const SizedBox(width: 10),
                      _actionButton(
                        title: isArabic ? 'مشاركة الرقم' : 'Share ID',
                        icon: Icons.share_outlined,
                        filled: true,
                        onTap: () => _shareId(deviceId),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Information card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: _cardDecoration(),
                    child: Column(
                      children: [
                        _infoRow(isArabic ? 'المريض' : 'Patient', patientName),
                        const Divider(height: 1, color: borderColor),
                        _infoRow(
                          isArabic ? 'الجهاز' : 'Device',
                          'MemorEye glasses',
                        ),
                        const Divider(height: 1, color: borderColor),

                        // Connection status
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isArabic
                                      ? 'حالة الاتصال'
                                      : 'Connection status',
                                  style: const TextStyle(
                                    color: subtitle,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isConnected
                                      ? const Color(0xFFE8F5EC)
                                      : const Color(0xFFFCEBED),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: isConnected
                                            ? const Color(0xFF4A8A61)
                                            : const Color(0xFFC85A65),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isConnected
                                          ? (isArabic ? 'متصل' : 'Connected')
                                          : (isArabic
                                                ? 'غير متصل'
                                                : 'Disconnected'),
                                      style: TextStyle(
                                        color: isConnected
                                            ? const Color(0xFF4A8A61)
                                            : const Color(0xFFC85A65),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: borderColor),
                        _infoRow(
                          isArabic ? 'الحسابات المرتبطة' : 'Linked accounts',
                          isArabic ? 'عرض العائلة' : 'See Family Access',
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isArabic
                                      ? 'إدارة أفراد العائلة ستتوفر لاحقاً'
                                      : 'Family Access will be available later.',
                                ),
                                backgroundColor: purple,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _emptyDevice(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.memory_outlined, color: purple, size: 48),
            const SizedBox(height: 15),
            Text(
              isArabic
                  ? 'لا يوجد جهاز مرتبط بهذا المريض'
                  : 'No device linked to this patient',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: darkPurple,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 15),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(isArabic ? 'رجوع' : 'Go back'),
            ),
          ],
        ),
      ),
    );
  }
}
