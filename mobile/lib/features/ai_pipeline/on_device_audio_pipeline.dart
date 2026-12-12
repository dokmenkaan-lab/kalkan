import 'dart:async';
import 'dart:typed_data';
import 'package:kalkan_core/kalkan_core.dart';

/// Abstraction over on-device ML runtimes so unit/widget tests can inject
/// deterministic fakes without loading native `.tflite` / `.onnx` binaries.
abstract interface class VadEngine {
  /// Returns probability [0..1] that a 30ms 16kHz PCM frame contains speech.
  double speechProbability(Int16List pcm16Frame);
}

abstract interface class AudioEventClassifier {
  /// Runs YAMNet (TFLite) on a 0.975s 16kHz window and returns top classes.
  Map<String, double> classifyWindow(Float32List normalizedSamples);
}

abstract interface class OnDeviceSpeechRecognizer {
  /// Runs quantized Whisper Tiny/Base on a short RAM-only utterance buffer.
  Future<String> transcribe(Float32List utterancePcm, {String language = 'tr'});
}

/// Privacy-first on-device audio pipeline:
/// 1. Microphone PCM stays in a volatile 3-second RAM ring buffer (never written to disk).
/// 2. Silero VAD (ONNX, ~1.8 MB) gates Whisper so ASR only runs when speech is active,
///    saving ~75% CPU/battery.
/// 3. YAMNet (TFLite, ~3.7 MB) classifies non-speech & distress acoustics
///    (scream, glass break, smoke alarm, crying, gunshot, explosion, impact).
/// 4. Whisper transcripts are matched in-RAM via [DistressKeywordMatcher] and
///    immediately discarded.
class OnDeviceAudioPipeline {
  OnDeviceAudioPipeline({
    required VadEngine vad,
    required AudioEventClassifier yamnet,
    required OnDeviceSpeechRecognizer whisper,
    DistressKeywordMatcher? keywordMatcher,
  })  : _vad = vad,
        _yamnet = yamnet,
        _whisper = whisper,
        _keywordMatcher = keywordMatcher ?? DistressKeywordMatcher();

  final VadEngine _vad;
  final AudioEventClassifier _yamnet;
  final OnDeviceSpeechRecognizer _whisper;
  final DistressKeywordMatcher _keywordMatcher;

  final List<double> _ramRingBuffer = [];
  static const int _sampleRate = 16000;
  static const int _maxBufferSamples = _sampleRate * 3; // 3 seconds max in RAM
  DateTime? _lastSpeechAt;

  static const Map<String, SignalType> _yamnetLabelMap = {
    'Screaming': SignalType.scream,
    'Crying, sobbing': SignalType.crying,
    'Baby cry, infant cry': SignalType.babyCrying,
    'Shatter': SignalType.glassBreak,
    'Glass': SignalType.glassBreak,
    'Gunshot, gunfire': SignalType.gunshot,
    'Explosion': SignalType.explosion,
    'Smoke detector, smoke alarm': SignalType.smokeAlarm,
    'Fire alarm': SignalType.smokeAlarm,
    'Thump, thud': SignalType.heavyImpactSound,
    'Pant': SignalType.hyperventilationSound,
  };

  /// Processes a 30ms 16kHz PCM frame. Returns zero or more [Observation]s.
  Future<List<Observation>> processFrame(
    Int16List frame,
    DateTime now,
  ) async {
    final observations = <Observation>[];
    final speechProb = _vad.speechProbability(frame);

    for (var i = 0; i < frame.length; i++) {
      _ramRingBuffer.add(frame[i] / 32768.0);
    }
    if (_ramRingBuffer.length > _maxBufferSamples) {
      _ramRingBuffer.removeRange(0, _ramRingBuffer.length - _maxBufferSamples);
    }

    if (speechProb >= 0.55) {
      _lastSpeechAt = now;
    }

    // Run YAMNet + Whisper when we have at least 1s of buffered audio.
    if (_ramRingBuffer.length >= _sampleRate) {
      final window = Float32List.fromList(
        _ramRingBuffer.sublist(_ramRingBuffer.length - _sampleRate),
      );
      final classes = _yamnet.classifyWindow(window);
      for (final entry in classes.entries) {
        final signal = _yamnetLabelMap[entry.key];
        if (signal != null && entry.value >= 0.45) {
          observations.add(Observation(
            type: signal,
            confidence: entry.value,
            timestamp: now,
            metadata: {'yamnet_label': entry.key},
          ));
        }
      }

      // Gate Whisper strictly behind Silero VAD to save battery.
      if (_lastSpeechAt != null &&
          now.difference(_lastSpeechAt!) <= const Duration(seconds: 1)) {
        final transcript = await _whisper.transcribe(window, language: 'tr');
        observations.addAll(_keywordMatcher.matchTranscript(transcript, now));
      }
    }

    return observations;
  }
}
