import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'language_service.dart';
import 'add_your_voice_screen.dart';

class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const green = Color(0xFF4A8A61);

  final FlutterTts flutterTts = FlutterTts();
  final AudioPlayer audioPlayer = AudioPlayer();

  String? savedVoicePath;
  int savedVoiceDuration = 0;

  bool isCustomVoiceSelected = false;
  bool isCustomVoicePlaying = false;
  bool isLoadingVoice = true;
  bool isPlaying = false;

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';

  String t(String en, String ar) => isArabic ? ar : en;
  @override
  void initState() {
    super.initState();
    loadSavedVoice();

    audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => isCustomVoicePlaying = false);
      }
    });
  }

  Future<void> loadSavedVoice() async {
    final prefs = await SharedPreferences.getInstance();

    final path = prefs.getString('memoreye_voice_sample_path');
    final duration = prefs.getInt('memoreye_voice_sample_duration') ?? 0;

    final selected = prefs.getBool('memoreye_selected_custom_voice') ?? false;

    final fileExists = path != null && await File(path).exists();

    if (!mounted) return;

    setState(() {
      savedVoicePath = fileExists ? path : null;
      savedVoiceDuration = fileExists ? duration : 0;
      isCustomVoiceSelected = fileExists && selected;
      isLoadingVoice = false;
    });
  }

  @override
  void dispose() {
    flutterTts.stop();
    audioPlayer.dispose();
    super.dispose();
  }

  Future<void> playCustomVoice() async {
    if (savedVoicePath == null) return;

    try {
      if (isCustomVoicePlaying) {
        await audioPlayer.stop();
        setState(() => isCustomVoicePlaying = false);
      } else {
        await flutterTts.stop();
        setState(() => isPlaying = false);

        await audioPlayer.play(DeviceFileSource(savedVoicePath!));

        setState(() => isCustomVoicePlaying = true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('Could not play your recording.', 'تعذر تشغيل تسجيلك.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> useCustomVoice() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('memoreye_selected_custom_voice', true);

    if (!mounted) return;

    setState(() {
      isCustomVoiceSelected = true;
    });
  }

  Future<void> useDefaultVoice() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('memoreye_selected_custom_voice', false);

    if (!mounted) return;

    setState(() {
      isCustomVoiceSelected = false;
    });
  }

  Future<void> playPreview() async {
    if (isPlaying) {
      await flutterTts.stop();
      if (mounted) setState(() => isPlaying = false);
      return;
    }

    setState(() => isPlaying = true);

    try {
      await flutterTts.setLanguage(isArabic ? 'ar' : 'en-US');
      await flutterTts.setSpeechRate(0.42);
      await flutterTts.setPitch(1.0);

      flutterTts.setCompletionHandler(() {
        if (mounted) setState(() => isPlaying = false);
      });

      flutterTts.setCancelHandler(() {
        if (mounted) setState(() => isPlaying = false);
      });

      await flutterTts.speak(
        t(
          'Hello, I am MemorEye. I am here to help you feel safe and comfortable.',
          'مرحباً، أنا ميمور آي. أنا هنا لمساعدتك على الشعور بالأمان والراحة.',
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => isPlaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Could not play the voice preview.',
                'تعذر تشغيل معاينة الصوت.',
              ),
            ),
          ),
        );
      }
    }
  }

  BoxDecoration cardDecoration({bool selected = false}) {
    return BoxDecoration(
      color: selected ? const Color(0xFFFAF8FD) : Colors.white,
      border: Border.all(
        color: selected ? purple : borderColor,
        width: selected ? 1.5 : 1,
      ),
      borderRadius: BorderRadius.circular(20),
    );
  }

  Widget _selectedLabel(String label) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF5ED),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '✓ $label',
          style: const TextStyle(
            color: green,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 25),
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
                  Text(
                    t('Voice', 'الصوت'),
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              Text(
                t(
                  'Choose the voice MemorEye uses to announce familiar people by name and to read your Voice Notes.',
                  'اختاري الصوت الذي تستخدمه MemorEye للتعرّف على الأشخاص المألوفين بالاسم وقراءة الملاحظات الصوتية.',
                ),
                style: const TextStyle(
                  color: subtitle,
                  fontSize: 13,
                  height: 1.55,
                ),
              ),

              const SizedBox(height: 18),

              // Default voice card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: cardDecoration(selected: !isCustomVoiceSelected),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: purple,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.volume_up,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('Default voice', 'الصوت الافتراضي'),
                                style: const TextStyle(
                                  color: darkPurple,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                t(
                                  'A clear, calm device voice. Ready to use.',
                                  'صوت واضح وهادئ للجهاز. جاهز للاستخدام.',
                                ),
                                style: const TextStyle(
                                  color: subtitle,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: useDefaultVoice,
                          icon: Icon(
                            isCustomVoiceSelected
                                ? Icons.radio_button_unchecked
                                : Icons.radio_button_checked,
                            color: purple,
                          ),
                        ),
                      ],
                    ),
                    if (!isCustomVoiceSelected) ...[
                      const SizedBox(height: 10),
                      _selectedLabel(t('Selected', 'محدد')),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: playPreview,
                        icon: Icon(isPlaying ? Icons.stop : Icons.play_arrow),
                        label: Text(
                          isPlaying
                              ? t('Stop preview', 'إيقاف المعاينة')
                              : t('Play preview', 'تشغيل معاينة'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: lavender,
                          foregroundColor: purple,
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 15),

              // Saved voice or empty state
              if (isLoadingVoice)
                const Center(child: CircularProgressIndicator())
              else if (savedVoicePath != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDecoration(selected: isCustomVoiceSelected),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: lavender,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person_outline,
                              color: purple,
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t('Your voice', 'صوتك'),
                                  style: const TextStyle(
                                    color: darkPurple,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${t('Your recorded sample', 'العينة المسجلة')} · '
                                  '${(savedVoiceDuration ~/ 60).toString().padLeft(2, '0')}:'
                                  '${(savedVoiceDuration % 60).toString().padLeft(2, '0')}',
                                  style: const TextStyle(
                                    color: subtitle,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            isCustomVoiceSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: purple,
                          ),
                        ],
                      ),
                      if (isCustomVoiceSelected) ...[
                        const SizedBox(height: 10),
                        _selectedLabel(t('Selected', 'محدد')),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: playCustomVoice,
                              icon: Icon(
                                isCustomVoicePlaying
                                    ? Icons.stop
                                    : Icons.play_arrow,
                              ),
                              label: Text(
                                isCustomVoicePlaying
                                    ? t('Stop', 'إيقاف')
                                    : t('Play preview', 'معاينة'),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: purple,
                                backgroundColor: lavender,
                                side: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: isCustomVoiceSelected
                                  ? null
                                  : useCustomVoice,
                              icon: const Icon(Icons.check),
                              label: Text(
                                t('Use this voice', 'استخدمي هذا الصوت'),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: purple,
                                side: const BorderSide(color: borderColor),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: borderColor),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.mic_none, color: purple, size: 40),
                      const SizedBox(height: 10),
                      Text(
                        t('No voice recorded yet', 'لم يتم تسجيل صوت بعد'),
                        style: const TextStyle(
                          color: darkPurple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        t(
                          'Record at least 90 seconds to create your voice sample.',
                          'سجّلي 90 ثانية على الأقل لإنشاء عينة صوتك.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: subtitle, fontSize: 12),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 15),

              // Add your voice button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final saved = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddYourVoiceScreen(),
                      ),
                    );

                    if (saved == true && mounted) {
                      await loadSavedVoice();
                    }
                  },
                  icon: const Icon(Icons.mic_none, size: 20),
                  label: Text(
                    savedVoicePath == null
                        ? t('Add Your Voice', 'أضيفي صوتك')
                        : t('Record a new sample', 'تسجيل عينة جديدة'),

                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: purple,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 15),

              // Information note
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: lavender,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, color: purple, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        t(
                          'Your voice sample will be prepared for future ElevenLabs integration. Voice cloning and smart-glasses audio output are not active yet.',
                          'سيتم تجهيز عينة صوتك للربط مستقبلاً مع ElevenLabs. استنساخ الصوت وتشغيله عبر النظارة غير مفعّلين حالياً.',
                        ),
                        style: const TextStyle(
                          color: darkPurple,
                          fontSize: 11,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
