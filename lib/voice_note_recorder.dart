import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

class VoiceNoteRecorder {
  static const int sampleRate = 16000;
  static const int maxSeconds = 60;
  static const int maxPcmBytes = sampleRate * 2 * maxSeconds;

  final AudioRecorder _recorder = AudioRecorder();

  final BytesBuilder _buffer = BytesBuilder();

  StreamSubscription<Uint8List>? _subscription;
  Completer<void>? _streamDone;

  bool _recording = false;
  Object? _streamError;

  bool get isRecording => _recording;

  int get durationMs {
    return (_buffer.length * 1000 ~/ (sampleRate * 2));
  }

  Future<void> start() async {
    if (_recording) {
      throw StateError('A recording is already running.');
    }

    if (!await _recorder.hasPermission()) {
      throw StateError('Microphone permission is required.');
    }

    _buffer.clear();
    _streamError = null;
    _streamDone = Completer<void>();

    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
      ),
    );

    _recording = true;

    _subscription = stream.listen(
      (chunk) {
        final remaining = maxPcmBytes - _buffer.length;

        if (remaining <= 0) return;

        if (chunk.length <= remaining) {
          _buffer.add(chunk);
        } else {
          _buffer.add(chunk.sublist(0, remaining));
        }
      },
      onError: (Object error) {
        _streamError = error;
      },
      onDone: () {
        final done = _streamDone;

        if (done != null && !done.isCompleted) {
          done.complete();
        }
      },
    );
  }

  Future<Uint8List> stop() async {
    if (!_recording) {
      throw StateError('No recording is running.');
    }

    try {
      await _recorder.stop();

      await _streamDone?.future.timeout(const Duration(seconds: 5));

      if (_streamError != null) {
        throw StateError('Audio recording failed.');
      }

      final pcm = _buffer.takeBytes();

      final usableLength = pcm.length - (pcm.length % 2);

      if (usableLength == 0) {
        throw StateError('The recording is empty.');
      }

      return _buildWav(Uint8List.sublistView(pcm, 0, usableLength));
    } finally {
      _recording = false;

      await _subscription?.cancel();
      _subscription = null;

      _buffer.clear();
      _streamDone = null;
    }
  }

  Future<void> cancel() async {
    try {
      if (_recording) {
        await _recorder.cancel();
      }
    } finally {
      _recording = false;

      await _subscription?.cancel();
      _subscription = null;

      _buffer.clear();
      _streamDone = null;
      _streamError = null;
    }
  }

  Uint8List _buildWav(Uint8List pcm) {
    const headerSize = 44;
    const channels = 1;
    const bitsPerSample = 16;
    const byteRate = sampleRate * channels * 2;

    final wav = Uint8List(headerSize + pcm.length);

    final header = ByteData.sublistView(wav);

    wav.setRange(0, 4, 'RIFF'.codeUnits);

    header.setUint32(4, 36 + pcm.length, Endian.little);

    wav.setRange(8, 12, 'WAVE'.codeUnits);
    wav.setRange(12, 16, 'fmt '.codeUnits);

    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);

    wav.setRange(36, 40, 'data'.codeUnits);

    header.setUint32(40, pcm.length, Endian.little);

    wav.setRange(headerSize, wav.length, pcm);

    return wav;
  }

  Future<void> dispose() async {
    try {
      await cancel();
    } finally {
      await _recorder.dispose();
    }
  }
}
