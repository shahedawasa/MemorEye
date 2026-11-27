import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'caregiver_session.dart';

class VoiceNotesScreen extends StatefulWidget {
  const VoiceNotesScreen({super.key});

  @override
  State<VoiceNotesScreen> createState() => _VoiceNotesScreenState();
}

class _VoiceNotesScreenState extends State<VoiceNotesScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const lightBackground = Color(0xFFF8F6FC);
  static const borderColor = Color(0xFFE7E1F0);
  static const subtitle = Color(0xFF80758F);

  final TextEditingController messageController = TextEditingController();
  final FlutterTts flutterTts = FlutterTts();

  bool isSpeaking = false;
  bool isPaused = false;

  bool isArabic = false;

  final List<Map<String, String>> messageHistory = [];
  @override
  void initState() {
    super.initState();

    flutterTts.setCompletionHandler(() {
      if (!mounted) return;

      setState(() {
        isSpeaking = false;
        isPaused = false;
      });
    });

    flutterTts.setErrorHandler((message) {
      if (!mounted) return;

      setState(() {
        isSpeaking = false;
        isPaused = false;
      });

      showMessage('Voice playback error: $message');
    });
  }

  @override
  void dispose() {
    flutterTts.stop();
    messageController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  void selectLanguage(bool arabic) {
    setState(() {
      isArabic = arabic;
      messageController.clear();
    });
  }

  Future<void> previewVoice() async {
    final message = messageController.text.trim();

    if (message.isEmpty) {
      showMessage('Please write a message first.');
      return;
    }

    try {
      await flutterTts.stop();

      await flutterTts.setLanguage(isArabic ? 'ar-SA' : 'en-US');

      await flutterTts.setSpeechRate(0.45);
      await flutterTts.setVolume(1.0);
      await flutterTts.setPitch(1.0);

      if (!mounted) return;

      setState(() {
        isSpeaking = true;
        isPaused = false;
      });

      await flutterTts.speak(message);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSpeaking = false;
        isPaused = false;
      });

      showMessage('Could not play voice: $e');
    }
  }

  Future<void> stopVoice() async {
    await flutterTts.stop();

    if (!mounted) return;

    setState(() {
      isSpeaking = false;
      isPaused = false;
    });
  }

  Future<void> pauseVoice() async {
    await flutterTts.pause();

    if (!mounted) return;

    setState(() {
      isPaused = true;
    });
  }

  Future<void> resumeVoice() async {
    await flutterTts.speak(messageController.text.trim());

    if (!mounted) return;

    setState(() {
      isSpeaking = true;
      isPaused = false;
    });
  }

  void sendMessage() {
    final message = messageController.text.trim();

    if (message.isEmpty) {
      showMessage('Please write a message first.');
      return;
    }

    setState(() {
      messageHistory.insert(0, {
        'message': message,
        'language': isArabic ? 'Arabic' : 'English',
        'dateTime': DateTime.now().toIso8601String(),
      });

      messageController.clear();
    });

    showMessage('Message added to demo history.');
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: lightBackground,
      child: SafeArea(
        child: Column(
          children: [
            // Back button
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                icon: const Icon(
                  Icons.arrow_back_ios_new,
                  color: darkPurple,
                  size: 21,
                ),
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Caregiver Voice Notes',
                                style: TextStyle(
                                  color: darkPurple,
                                  fontSize: 25,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 7),
                              Text(
                                'Write a reminder or a reassuring message '
                                'for ${CaregiverSession.patientData?['fullName'] ?? 'the patient'}. Preview it aloud on your phone.',
                                style: TextStyle(
                                  color: subtitle,
                                  fontSize: 14,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 30),

                    // Language title
                    const Text(
                      'Message language',
                      style: TextStyle(
                        color: darkPurple,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Language selector
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: lightBackground,
                        border: Border.all(color: borderColor, width: 1.3),
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _languageButton(
                              'English',
                              !isArabic,
                              () => selectLanguage(false),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: _languageButton(
                              'العربية',
                              isArabic,
                              () => selectLanguage(true),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 27),

                    // Message title and counter
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Your message',
                          style: TextStyle(
                            color: darkPurple,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: messageController,
                          builder: (context, value, child) {
                            return Text(
                              '${value.text.length} / 500',
                              style: const TextStyle(
                                color: subtitle,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Message input
                    TextField(
                      controller: messageController,
                      maxLength: 500,
                      maxLines: 6,
                      minLines: 6,
                      textDirection: isArabic
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(
                        color: darkPurple,
                        fontSize: 16,
                        height: 1.5,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: isArabic
                            ? 'مثال: مرحباً أبي، سارة معك. الغداء الساعة الثانية. أحبك.'
                            : 'For example: Hi Dad, Sarah here. Lunch is at noon. I love you.',
                        hintTextDirection: isArabic
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        hintStyle: const TextStyle(
                          color: subtitle,
                          fontSize: 15,
                          height: 1.5,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.all(18),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(23),
                          borderSide: const BorderSide(
                            color: borderColor,
                            width: 1.4,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(23),
                          borderSide: const BorderSide(
                            color: purple,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Preferred voice
                    Row(
                      children: [
                        const Text(
                          'Preferred voice: ',
                          style: TextStyle(color: purple, fontSize: 14),
                        ),
                        Text(
                          isArabic ? 'Arabic default voice' : 'Default voice',
                          style: const TextStyle(
                            color: purple,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 17),

                    // Preview button
                    // Voice controls
                    if (!isSpeaking)
                      SizedBox(
                        width: double.infinity,
                        height: 57,
                        child: ElevatedButton.icon(
                          onPressed: previewVoice,
                          icon: const Icon(
                            Icons.volume_up_outlined,
                            color: purple,
                            size: 23,
                          ),
                          label: const Text(
                            'Preview voice',
                            style: TextStyle(
                              color: purple,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: lavender,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(19),
                            ),
                          ),
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: stopVoice,
                              icon: const Icon(Icons.stop, color: purple),
                              label: const Text(
                                'Stop',
                                style: TextStyle(color: purple),
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 55),
                                side: const BorderSide(color: borderColor),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: isPaused ? resumeVoice : pauseVoice,
                              icon: Icon(
                                isPaused ? Icons.play_arrow : Icons.pause,
                                color: Colors.white,
                              ),
                              label: Text(
                                isPaused ? 'Resume' : 'Pause',
                                style: const TextStyle(color: Colors.white),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: purple,
                                minimumSize: const Size(double.infinity, 55),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                    const SizedBox(height: 20),

                    // Send button
                    SizedBox(
                      width: double.infinity,
                      height: 65,
                      child: ElevatedButton.icon(
                        onPressed: sendMessage,
                        icon: const Icon(
                          Icons.send_outlined,
                          color: Colors.white,
                          size: 24,
                        ),
                        label: const Text(
                          'Send to smart glasses',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: purple,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 35),

                    // History title
                    const Text(
                      'Message history',
                      style: TextStyle(
                        color: darkPurple,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 15),

                    // History
                    _historySection(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _languageButton(String title, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: 53,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          border: selected ? Border.all(color: purple, width: 1.5) : null,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: selected ? purple : subtitle,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _historySection() {
    if (messageHistory.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 35),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: borderColor, width: 1.3),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Column(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: lavender,
              child: Icon(Icons.chat_bubble_outline, color: purple, size: 29),
            ),
            SizedBox(height: 13),
            Text(
              'No messages yet',
              style: TextStyle(
                color: darkPurple,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Your sent messages will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: subtitle, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Column(
      children: messageHistory.map((item) {
        final arabic = item['language'] == 'Arabic';
        final dateTime = DateTime.parse(item['dateTime']!);
        final formattedDate =
            '${_monthName(dateTime.month)} ${dateTime.day}, '
            '${dateTime.hour > 12 ? dateTime.hour - 12 : dateTime.hour}:'
            '${dateTime.minute.toString().padLeft(2, '0')} '
            '${dateTime.hour >= 12 ? 'PM' : 'AM'}';

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: borderColor, width: 1.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F4EC),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Demo sent',
                      style: TextStyle(
                        color: Color(0xFF47966A),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: lavender,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item['language']!,
                      style: const TextStyle(
                        color: purple,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formattedDate,
                    style: const TextStyle(color: subtitle, fontSize: 11),
                  ),
                ],
              ),

              const SizedBox(height: 13),

              Text(
                item['message']!,
                textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
                style: const TextStyle(
                  color: darkPurple,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 13),

              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        messageController.text = item['message']!;
                        isArabic = arabic;
                      });
                    },
                    icon: const Icon(Icons.reply, color: purple, size: 18),
                    label: const Text(
                      'Reuse',
                      style: TextStyle(
                        color: purple,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 11,
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  TextButton.icon(
                    onPressed: () async {
                      await flutterTts.stop();

                      await flutterTts.setLanguage(arabic ? 'ar-SA' : 'en-US');

                      await flutterTts.setSpeechRate(0.45);
                      await flutterTts.setVolume(1.0);
                      await flutterTts.setPitch(1.0);

                      if (!mounted) return;

                      setState(() {
                        isSpeaking = true;
                        isPaused = false;
                      });

                      await flutterTts.speak(item['message']!);
                    },
                    icon: const Icon(Icons.play_arrow, color: purple, size: 20),
                    label: const Text(
                      'Replay',
                      style: TextStyle(
                        color: purple,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                  TextButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (dialogContext) {
                          return AlertDialog(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            title: const Text(
                              'Delete message?',
                              style: TextStyle(
                                color: darkPurple,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            content: const Text(
                              'Are you sure you want to delete this message?',
                              style: TextStyle(color: subtitle),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () {
                                  Navigator.pop(dialogContext);
                                },
                                child: const Text(
                                  'Cancel',
                                  style: TextStyle(color: subtitle),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    messageHistory.remove(item);
                                  });

                                  Navigator.pop(dialogContext);
                                  showMessage('Message deleted.');
                                },
                                child: const Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: Color(0xFFC85A65),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Color(0xFFC85A65),
                      size: 19,
                    ),
                    label: const Text(
                      'Delete',
                      style: TextStyle(
                        color: Color(0xFFC85A65),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  String _monthName(int month) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return months[month - 1];
  }
}
