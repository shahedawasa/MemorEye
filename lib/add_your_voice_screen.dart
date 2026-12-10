import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'language_service.dart';

class AddYourVoiceScreen extends StatefulWidget {
  const AddYourVoiceScreen({super.key});

  @override
  State<AddYourVoiceScreen> createState() => _AddYourVoiceScreenState();
}

class _AddYourVoiceScreenState extends State<AddYourVoiceScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);
  static const minimumSeconds = 30;

  final AudioRecorder recorder = AudioRecorder();
  final AudioPlayer player = AudioPlayer();

  Timer? recordingTimer;

  int elapsedSeconds = 0;
  bool isRecording = false;
  bool isPlaying = false;
  bool isSaving = false;

  String? recordingPath;

  bool get isArabic => LanguageService.currentLocale.value.languageCode == 'ar';

  String t(String en, String ar) => isArabic ? ar : en;

  bool get canStop => elapsedSeconds >= minimumSeconds;

  bool get hasValidRecording =>
      recordingPath != null && elapsedSeconds >= minimumSeconds;

  String get formattedTime {
    final minutes = elapsedSeconds ~/ 60;
    final seconds = elapsedSeconds % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();

    player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => isPlaying = false);
      }
    });
  }

  @override
  void dispose() {
    recordingTimer?.cancel();
    recorder.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> startRecording() async {
    try {
      final hasPermission = await recorder.hasPermission();

      if (!hasPermission) {
        showMessage(
          t(
            'Microphone permission is required.',
            'يجب السماح باستخدام الميكروفون.',
          ),
        );
        return;
      }

      await player.stop();

      if (recordingPath != null) {
        final oldFile = File(recordingPath!);
        if (await oldFile.exists()) {
          await oldFile.delete();
        }
      }

      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          'voice_sample_${DateTime.now().millisecondsSinceEpoch}.m4a';

      final path = '${directory.path}/$fileName';

      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );

      setState(() {
        elapsedSeconds = 0;
        recordingPath = null;
        isRecording = true;
        isPlaying = false;
      });

      recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
        if (!mounted || !isRecording) return;

        setState(() {
          elapsedSeconds++;
        });

        if (elapsedSeconds >= minimumSeconds) {
          await stopRecording();
        }
      });
    } catch (e) {
      showMessage(
        t(
          'Could not start recording. Please try again.',
          'تعذر بدء التسجيل. حاول مرة أخرى.',
        ),
      );
    }
  }

  Future<void> stopRecording() async {
    if (!isRecording || !canStop) return;

    try {
      recordingTimer?.cancel();

      final path = await recorder.stop();

      if (!mounted) return;

      setState(() {
        isRecording = false;
        recordingPath = path;
      });

      if (path == null) {
        showMessage(t('Recording could not be saved.', 'تعذر حفظ التسجيل.'));
      }
    } catch (e) {
      showMessage(t('Could not stop recording.', 'تعذر إيقاف التسجيل.'));
    }
  }

  Future<void> playRecording() async {
    if (recordingPath == null) return;

    try {
      if (isPlaying) {
        await player.stop();
        setState(() => isPlaying = false);
      } else {
        await player.play(DeviceFileSource(recordingPath!));
        setState(() => isPlaying = true);
      }
    } catch (e) {
      showMessage(t('Could not play the recording.', 'تعذر تشغيل التسجيل.'));
    }
  }

  Future<void> saveRecording() async {
    if (!hasValidRecording || isSaving) return;

    setState(() => isSaving = true);

    try {
      final file = File(recordingPath!);

      if (!await file.exists()) {
        throw Exception('Recording file not found');
      }

      final preferences = await SharedPreferences.getInstance();

      await preferences.setString('memoreye_voice_sample_path', recordingPath!);

      await preferences.setInt(
        'memoreye_voice_sample_duration',
        elapsedSeconds,
      );

      if (!mounted) return;

      showMessage(
        t(
          'Your voice sample has been saved on this device.',
          'تم حفظ عينة صوتك على هذا الجهاز.',
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      showMessage(
        t('Could not save your voice sample.', 'تعذر حفظ عينة صوتك.'),
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  Future<void> resetRecording() async {
    if (isRecording) {
      recordingTimer?.cancel();
      await recorder.stop();
    }

    await player.stop();

    if (recordingPath != null) {
      final file = File(recordingPath!);
      if (await file.exists()) {
        await file.delete();
      }
    }

    if (!mounted) return;

    setState(() {
      elapsedSeconds = 0;
      recordingPath = null;
      isRecording = false;
      isPlaying = false;
    });
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  BoxDecoration cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(20),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = (elapsedSeconds / minimumSeconds).clamp(0.0, 1.0);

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
                    t('Add Your Voice', 'أضف صوتك'),
                    style: const TextStyle(
                      color: darkPurple,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              Text(
                t(
                  'Read a few warm sentences in your normal voice. Find a quiet spot. You can listen before saving.',
                  'اقرأ بعض الجمل بصوتك الطبيعي. اختار مكاناً هادئاً، ويمكنك الاستماع للتسجيل قبل حفظه.',
                ),
                style: const TextStyle(
                  color: subtitle,
                  fontSize: 13,
                  height: 1.55,
                ),
              ),

              const SizedBox(height: 18),

              // Recording card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: cardDecoration(),
                child: Column(
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(
                        color: lavender,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isRecording ? Icons.mic : Icons.mic_none,
                        color: purple,
                        size: 43,
                      ),
                    ),

                    const SizedBox(height: 14),

                    Text(
                      isRecording
                          ? t('Recording...', 'جارٍ التسجيل...')
                          : hasValidRecording
                          ? t('Recording completed', 'اكتمل التسجيل')
                          : t('Ready to record', 'جاهز للتسجيل'),
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formattedTime,
                          style: const TextStyle(
                            color: darkPurple,
                            fontSize: 37,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Text(
                            '/ 00:30',
                            style: const TextStyle(
                              color: subtitle,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 9,
                        backgroundColor: lavender,
                        valueColor: const AlwaysStoppedAnimation<Color>(purple),
                      ),
                    ),

                    const SizedBox(height: 14),

                    Text(
                      isRecording
                          ? canStop
                                ? t(
                                    'Minimum duration reached. You can stop recording now.',
                                    'وصلتِ للمدة المطلوبة. يمكنك إيقاف التسجيل الآن.',
                                  )
                                : t(
                                    'Keep recording until you complete at least 90 seconds.',
                                    'استمر بالتسجيل حتى تكمل 30 ثانية على الأقل.',
                                  )
                          : hasValidRecording
                          ? t(
                              'Your recording is ready. Listen before saving.',
                              'التسجيل جاهز. استمع إليه قبل الحفظ.',
                            )
                          : t(
                              'Record for at least 90 seconds. You can record for longer.',
                              'سجّل لمدة 30 ثانية على الأقل، ويمكنك التسجيل لمدة أطول.',
                            ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: subtitle,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Text(
                      t(
                        'Try: "Hello, it is me. I love you and I am coming to visit soon."',
                        'جرّب: "مرحباً، أنا هنا. أحبك وسآتي لزيارتك قريباً."',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: purple,
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Start recording
              if (!isRecording && recordingPath == null)
                _primaryButton(
                  title: t('Start Recording', 'ابدأ التسجيل'),
                  icon: Icons.mic,
                  onPressed: startRecording,
                ),

              // Stop recording
              if (isRecording)
                _primaryButton(
                  title: t('Stop Recording', 'إيقاف التسجيل'),
                  icon: Icons.stop,
                  onPressed: canStop ? stopRecording : null,
                ),

              // Preview, save and retry
              if (hasValidRecording && !isRecording) ...[
                _primaryButton(
                  title: isPlaying
                      ? t('Stop Preview', 'إيقاف الاستماع')
                      : t('Listen to Recording', 'استمع للتسجيل'),
                  icon: isPlaying ? Icons.stop : Icons.play_arrow,
                  onPressed: playRecording,
                ),

                const SizedBox(height: 10),

                _primaryButton(
                  title: isSaving
                      ? t('Saving...', 'جارٍ الحفظ...')
                      : t('Save Voice', 'حفظ الصوت'),
                  icon: Icons.check,
                  onPressed: isSaving ? null : saveRecording,
                ),

                const SizedBox(height: 8),

                TextButton.icon(
                  onPressed: resetRecording,
                  icon: const Icon(Icons.refresh, color: purple),
                  label: Text(
                    t('Record Again', 'إعادة التسجيل'),
                    style: const TextStyle(
                      color: purple,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await resetRecording();

                    if (!context.mounted) return;

                    Navigator.pop(context);
                  },
                  child: Text(
                    t('Cancel', 'إلغاء'),
                    style: const TextStyle(
                      color: purple,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],

              if (!isRecording && recordingPath == null) ...[
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      t('Cancel', 'إلغاء'),
                      style: const TextStyle(
                        color: purple,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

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
                    const Icon(Icons.shield_outlined, color: purple, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        t(
                          'Nothing is saved until you tap Save Voice. Your sample is stored locally for now and can be prepared for future ElevenLabs integration.',
                          'لن يتم حفظ التسجيل حتى تضغط على حفظ الصوت. سيتم تخزين العينة محلياً حالياً وتجهيزها للربط مع ElevenLabs مستقبلاً.',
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

  Widget _primaryButton({
    required String title,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 51,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        label: Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          disabledBackgroundColor: lavender,
          disabledForegroundColor: subtitle,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
