import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'caregiver_session.dart';
import 'voice_note_recorder.dart';
import 'voice_notes_service.dart';

class VoiceNotesScreen extends StatefulWidget {
  const VoiceNotesScreen({super.key});

  @override
  State<VoiceNotesScreen> createState() => _VoiceNotesScreenState();
}

class _VoiceNotesScreenState extends State<VoiceNotesScreen> {
  static const purple = Color(0xFF6546A6);
  static const darkPurple = Color(0xFF28223A);
  static const lavender = Color(0xFFF0EAF9);
  static const background = Color(0xFFF8F6FC);
  static const border = Color(0xFFE7E1F0);
  static const muted = Color(0xFF80758F);
  static const red = Color(0xFFC85A65);

  final _message = TextEditingController();
  final _recorder = VoiceNoteRecorder();
  final _player = AudioPlayer();
  final _tts = FlutterTts();
  final _stopwatch = Stopwatch();

  late final String? _uid;
  late final String? _patientId;

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notesSubscription;

  StreamSubscription<void>? _playbackSubscription;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _notes = [];

  Timer? _timer;

  bool _recordMode = false;
  bool _recording = false;
  bool _busy = false;
  bool _loading = true;
  bool _accessLost = false;

  String _language = 'en';
  String? _playingKey;
  String? _historyError;

  int _elapsedSeconds = 0;

  Uint8List? _draftAudio;

  bool get _sessionValid =>
      !_accessLost &&
      _uid != null &&
      _patientId != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid &&
      CaregiverSession.caregiverId == _uid &&
      CaregiverSession.patientId == _patientId &&
      CaregiverSession.canSendVoiceNotes;

  @override
  void initState() {
    super.initState();

    _uid = CaregiverSession.caregiverId;
    _patientId = CaregiverSession.patientId;

    _playbackSubscription = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;

      setState(() => _playingKey = null);
    });

    _tts.setCompletionHandler(() {
      if (!mounted) return;

      if (_playingKey?.startsWith('tts:') == true) {
        setState(() => _playingKey = null);
      }
    });

    _tts.setErrorHandler((_) {
      if (!mounted) return;

      setState(() => _playingKey = null);
      _showMessage('Unable to play this text message.');
    });

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid != _uid) {
        _loseAccess();
      }
    });

    _subscribeNotes();
  }

  void _subscribeNotes() {
    if (!_sessionValid) return;

    _notesSubscription?.cancel();

    setState(() {
      _loading = true;
      _historyError = null;
      _notes = [];
    });

    _notesSubscription =
        VoiceNotesService.watchNotes(uid: _uid!, patientId: _patientId!).listen(
          (snapshot) {
            if (!mounted || !_sessionValid) return;

            // Do not display unconfirmed cached records.
            if (snapshot.metadata.isFromCache ||
                snapshot.metadata.hasPendingWrites) {
              setState(() {
                _notes = [];
                _loading = true;
              });

              return;
            }

            final notes = snapshot.docs.toList();

            int timestamp(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
              final value = doc.data()['createdAt'];

              return value is Timestamp ? value.millisecondsSinceEpoch : 0;
            }

            notes.sort((a, b) => timestamp(b).compareTo(timestamp(a)));

            setState(() {
              _notes = notes;
              _loading = false;
              _historyError = null;
            });
          },
          onError: (Object error) {
            if (!mounted) return;

            if (error is FirebaseException &&
                error.code == 'permission-denied') {
              _loseAccess();
              return;
            }

            setState(() {
              _notes = [];
              _loading = false;
              _historyError = 'Unable to load voice notes.';
            });
          },
        );
  }

  void _loseAccess() {
    _timer?.cancel();
    _stopwatch.stop();

    _notesSubscription?.cancel();

    unawaited(_recorder.cancel());
    unawaited(_player.stop());
    unawaited(_tts.stop().then<void>((_) {}));

    if (!mounted) return;

    setState(() {
      _accessLost = true;
      _notes = [];
      _recording = false;
      _draftAudio = null;
      _playingKey = null;
    });

    _message.clear();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopwatch.stop();

    _authSubscription?.cancel();
    _notesSubscription?.cancel();
    _playbackSubscription?.cancel();

    unawaited(_recorder.dispose());
    unawaited(_player.dispose());
    unawaited(_tts.stop().then<void>((_) {}));

    _message.dispose();

    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted || !_sessionValid) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: purple));
  }

  String _errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      return error.message ?? 'Unable to complete the request.';
    }

    if (error is StateError) {
      return error.message;
    }

    return 'Something went wrong. Please try again.';
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }

  Future<void> _stopPlayback() async {
    await _player.stop();
    await _tts.stop();

    if (mounted) {
      setState(() => _playingKey = null);
    }
  }

  Future<void> _playText(String text, String language, String key) async {
    if (!_sessionValid || _busy || _recording) return;

    if (text.trim().isEmpty) {
      _showMessage('Please write a message first.');
      return;
    }

    setState(() => _busy = true);

    try {
      final wasPlaying = _playingKey == key;

      await _stopPlayback();

      if (wasPlaying || !mounted || !_sessionValid) return;

      final voices = await _tts.getVoices;

      final matchingVoices = <Map<String, String>>[];

      if (voices is List) {
        for (final voice in voices) {
          if (voice is! Map) continue;

          final locale = voice['locale']?.toString() ?? '';
          final name = voice['name']?.toString() ?? '';

          final normalized = locale.toLowerCase().replaceAll('_', '-');

          if (name.isNotEmpty &&
              (normalized == language || normalized.startsWith('$language-'))) {
            matchingVoices.add({'name': name, 'locale': locale});
          }
        }
      }

      if (matchingVoices.isEmpty) {
        if (language == 'ar') {
          throw StateError('Arabic voice is unavailable on this device.');
        }

        await _tts.setLanguage('en-US');
      } else {
        final preferred = language == 'ar' ? 'ar-sa' : 'en-us';

        final selectedVoice = matchingVoices.firstWhere(
          (voice) =>
              voice['locale']!.toLowerCase().replaceAll('_', '-') == preferred,
          orElse: () => matchingVoices.first,
        );

        await _tts.setLanguage(selectedVoice['locale']!);
        await _tts.setVoice(selectedVoice);
      }

      await _tts.setSpeechRate(0.45);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);

      if (!mounted || !_sessionValid) return;

      setState(() => _playingKey = key);

      await _tts.speak(text);
    } catch (error) {
      if (mounted) {
        setState(() => _playingKey = null);
      }

      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _playAudio({
    required String key,
    String? noteId,
    Uint8List? bytes,
  }) async {
    if (_busy || _recording || !_sessionValid) return;

    setState(() => _busy = true);

    try {
      final wasPlaying = _playingKey == key;

      await _stopPlayback();

      if (wasPlaying || !mounted || !_sessionValid) return;

      final audio =
          bytes ??
          await VoiceNotesService.getRecording(
            uid: _uid!,
            patientId: _patientId!,
            noteId: noteId!,
          );

      if (!mounted || !_sessionValid) return;

      if (noteId != null && !_notes.any((note) => note.id == noteId)) {
        return;
      }

      setState(() => _playingKey = key);

      await _player.play(BytesSource(audio, mimeType: 'audio/wav'));
    } catch (error) {
      if (mounted) {
        setState(() => _playingKey = null);
      }

      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _startRecording() async {
    if (_busy || _recording || !_sessionValid) return;

    setState(() => _busy = true);

    try {
      await _stopPlayback();

      await _recorder.start();

      if (!mounted || !_sessionValid) {
        await _recorder.cancel();
        return;
      }

      _stopwatch
        ..reset()
        ..start();

      setState(() {
        _draftAudio = null;
        _elapsedSeconds = 0;
        _recording = true;
      });

      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || !_recording) return;

        if (!_sessionValid) {
          _loseAccess();
          return;
        }

        setState(() {
          _elapsedSeconds = _stopwatch.elapsed.inSeconds.clamp(0, 60).toInt();
        });

        if (_elapsedSeconds >= 60) {
          unawaited(_stopRecording());
        }
      });
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _stopRecording() async {
    if (_busy || !_recording) return;

    _timer?.cancel();
    _stopwatch.stop();

    setState(() => _busy = true);

    try {
      final audio = await _recorder.stop();

      if (!mounted || !_sessionValid) return;

      setState(() {
        _draftAudio = audio;

        _elapsedSeconds =
            (audio.length - 44) ~/ (VoiceNoteRecorder.sampleRate * 2);
      });
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _discardRecording() async {
    if (_busy || _recording || !_sessionValid) return;

    setState(() => _busy = true);

    try {
      await _stopPlayback();

      if (!mounted || !_sessionValid) return;

      setState(() {
        _draftAudio = null;
        _elapsedSeconds = 0;
      });
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _saveNote() async {
    if (_busy || _recording || !_sessionValid) return;

    final text = _message.text.trim();
    final audio = _draftAudio;
    final recordingMode = _recordMode;

    if (recordingMode && audio == null) {
      _showMessage('Please record a message first.');
      return;
    }

    if (!recordingMode && text.isEmpty) {
      _showMessage('Please write a message first.');
      return;
    }

    setState(() => _busy = true);

    try {
      await _stopPlayback();

      if (!mounted || !_sessionValid) return;

      if (recordingMode) {
        await VoiceNotesService.createRecording(
          uid: _uid!,
          patientId: _patientId!,
          audioBytes: audio!,
        );
      } else {
        await VoiceNotesService.createTextNote(
          uid: _uid!,
          patientId: _patientId!,
          text: text,
          language: _language,
        );
      }

      if (!mounted || !_sessionValid) return;

      setState(() {
        if (recordingMode) {
          _draftAudio = null;
          _elapsedSeconds = 0;
        } else {
          _message.clear();
        }
      });

      _showMessage('Voice note saved successfully.');
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _removeNote(String noteId) async {
    if (_busy || _recording || !_sessionValid) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove voice note?'),
        content: const Text(
          'This note will be removed from the voice notes history.',
        ),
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

    if (!mounted || !_sessionValid || confirmed != true) return;

    setState(() => _busy = true);

    try {
      await _stopPlayback();

      final result = await VoiceNotesService.removeNote(
        uid: _uid!,
        patientId: _patientId!,
        noteId: noteId,
      );

      _showMessage(
        result['cleanupComplete'] == true
            ? 'Voice note removed.'
            : 'Note removed. Storage cleanup is pending.',
      );
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy && !_recording,
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: darkPurple,
          title: const Text(
            'Voice Notes',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: !_sessionValid
            ? const Center(child: Text('Access denied.'))
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'Create a voice note',
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Write a message or record your own voice.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.edit_outlined),
                        label: Text('Write message'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.mic_none),
                        label: Text('Record voice'),
                      ),
                    ],
                    selected: {_recordMode},
                    onSelectionChanged: _busy || _recording
                        ? null
                        : (selected) {
                            setState(() {
                              _recordMode = selected.first;
                            });
                            unawaited(_stopPlayback());
                          },
                  ),
                  const SizedBox(height: 20),
                  _recordMode ? _recordingCard() : _textCard(),
                  const SizedBox(height: 28),
                  const Text(
                    'Voice Notes History',
                    style: TextStyle(
                      color: darkPurple,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Saved notes are not yet delivered to the patient device.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  ..._historyWidgets(),
                ],
              ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: child,
    );
  }

  Widget _textCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'ar', label: Text('العربية')),
            ],
            selected: {_language},
            onSelectionChanged: _busy
                ? null
                : (selected) {
                    setState(() => _language = selected.first);
                  },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _message,
            enabled: !_busy,
            maxLength: 1000,
            maxLines: 5,
            textDirection: _language == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr,
            decoration: InputDecoration(
              hintText: _language == 'ar'
                  ? 'اكتب رسالتك هنا...'
                  : 'Write your message here...',
              filled: true,
              fillColor: background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _playText(_message.text.trim(), _language, 'tts:draft'),
            icon: Icon(
              _playingKey == 'tts:draft'
                  ? Icons.stop
                  : Icons.volume_up_outlined,
            ),
            label: Text(
              _playingKey == 'tts:draft' ? 'Stop preview' : 'Preview message',
            ),
          ),
          const SizedBox(height: 10),
          _saveButton(),
        ],
      ),
    );
  }

  Widget _recordingCard() {
    return _card(
      child: Column(
        children: [
          const SizedBox(height: 6),
          CircleAvatar(
            radius: 43,
            backgroundColor: _recording ? red : lavender,
            child: Icon(
              Icons.mic,
              size: 38,
              color: _recording ? Colors.white : purple,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '${_formatDuration(_elapsedSeconds)} / 01:00',
            style: const TextStyle(
              color: darkPurple,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _recording
                ? 'Recording...'
                : _draftAudio == null
                ? 'Record a voice message'
                : 'Recording ready',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 20),
          if (_draftAudio == null || _recording)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _busy
                    ? null
                    : _recording
                    ? _stopRecording
                    : _startRecording,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _recording ? red : purple,
                  foregroundColor: Colors.white,
                ),
                icon: Icon(_recording ? Icons.stop : Icons.mic),
                label: Text(_recording ? 'Stop recording' : 'Start recording'),
              ),
            ),
          if (_draftAudio != null && !_recording) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () =>
                            _playAudio(key: 'audio:draft', bytes: _draftAudio),
                  icon: Icon(
                    _playingKey == 'audio:draft'
                        ? Icons.stop
                        : Icons.play_arrow,
                  ),
                  label: Text(
                    _playingKey == 'audio:draft' ? 'Stop' : 'Preview',
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _discardRecording,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Discard'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _saveButton(),
          ],
        ],
      ),
    );
  }

  Widget _saveButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: _busy || _recording ? null : _saveNote,
        style: ElevatedButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.save_outlined),
        label: const Text('Save voice note'),
      ),
    );
  }

  List<Widget> _historyWidgets() {
    if (_loading) {
      return const [Center(child: CircularProgressIndicator(color: purple))];
    }

    if (_historyError != null) {
      return [
        Text(_historyError!),
        TextButton(onPressed: _subscribeNotes, child: const Text('Try again')),
      ];
    }

    if (_notes.isEmpty) {
      return [
        _card(
          child: const Column(
            children: [
              Icon(Icons.record_voice_over_outlined, color: muted, size: 35),
              SizedBox(height: 12),
              Text('No voice notes yet.'),
            ],
          ),
        ),
      ];
    }

    return _notes.map(_noteCard).toList();
  }

  Widget _noteCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();

    final recording = data['type'] == 'recording';

    final key = recording ? 'audio:${doc.id}' : 'tts:${doc.id}';

    final canRemove =
        CaregiverSession.isPrimaryCaregiver || data['createdBy'] == _uid;

    final rawDate = data['createdAt'];

    final date = rawDate is Timestamp ? rawDate.toDate() : null;

    final dateLabel = date == null
        ? ''
        : '${date.day}/${date.month}/${date.year}';

    final duration = data['durationMs'] is num
        ? (data['durationMs'] as num).toInt() ~/ 1000
        : 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _card(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: lavender,
              child: IconButton(
                onPressed: _busy || _recording
                    ? null
                    : () {
                        if (recording) {
                          _playAudio(key: key, noteId: doc.id);
                        } else {
                          _playText(
                            data['text']?.toString() ?? '',
                            data['language']?.toString() ?? 'en',
                            key,
                          );
                        }
                      },
                icon: Icon(
                  _playingKey == key ? Icons.stop : Icons.play_arrow,
                  color: purple,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recording
                        ? 'Voice recording'
                        : data['text']?.toString() ?? '',
                    style: const TextStyle(
                      color: darkPurple,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${data['createdByName'] ?? 'User'} · $dateLabel',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    recording
                        ? 'Duration: ${_formatDuration(duration)}'
                        : data['language'] == 'ar'
                        ? 'Arabic · Text-to-Speech'
                        : 'English · Text-to-Speech',
                    style: const TextStyle(color: purple, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Saved',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (canRemove)
              IconButton(
                onPressed: _busy || _recording
                    ? null
                    : () => _removeNote(doc.id),
                icon: const Icon(Icons.delete_outline, color: red),
              ),
          ],
        ),
      ),
    );
  }
}
