import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:kalkan_core/kalkan_core.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../monitoring/presentation/monitoring_view_model.dart';
import 'on_device_audio_pipeline.dart';

/// On-device VAD using frame RMS energy + Zero-Crossing Rate (ZCR).
/// Acts as a drop-in [VadEngine] until Silero ONNX weights are bundled.
class AcousticEnergyVad implements VadEngine {
  @override
  double speechProbability(Int16List pcm16Frame) {
    if (pcm16Frame.isEmpty) return 0.0;
    double sumSq = 0.0;
    int zeroCrossings = 0;
    int prev = pcm16Frame[0];

    for (var i = 0; i < pcm16Frame.length; i++) {
      final norm = pcm16Frame[i] / 32768.0;
      sumSq += norm * norm;
      if ((pcm16Frame[i] >= 0) != (prev >= 0)) {
        zeroCrossings++;
      }
      prev = pcm16Frame[i];
    }

    final rms = math.sqrt(sumSq / pcm16Frame.length);
    final zcr = zeroCrossings / pcm16Frame.length;
    if (rms < 0.03) return 0.05;
    // Speech typically has moderate-to-high RMS and ZCR in [0.02, 0.35].
    final zcrScore = (zcr >= 0.02 && zcr <= 0.40) ? 0.35 : 0.15;
    return (rms * 3.0 + zcrScore).clamp(0.0, 1.0);
  }
}

/// Real-time acoustic distress & impact classifier on 1-second 16kHz PCM windows.
/// Detects high-energy screams, sustained loud shouting, and sharp impact transients
/// purely in RAM (never writes audio to disk).
class RealTimeAcousticClassifier implements AudioEventClassifier {
  int _loudWindowsInRow = 0;

  @override
  Map<String, double> classifyWindow(Float32List normalizedSamples) {
    if (normalizedSamples.isEmpty) return const {};

    double sumSq = 0.0;
    double peak = 0.0;
    int zeroCrossings = 0;

    for (var i = 0; i < normalizedSamples.length; i++) {
      final s = normalizedSamples[i];
      final abs = s.abs();
      if (abs > peak) peak = abs;
      sumSq += s * s;
      if (i > 0 && (s >= 0) != (normalizedSamples[i - 1] >= 0)) {
        zeroCrossings++;
      }
    }

    final rms = math.sqrt(sumSq / normalizedSamples.length);
    final zcr = zeroCrossings / normalizedSamples.length;
    final crestFactor = rms > 1e-4 ? peak / rms : 1.0;

    final results = <String, double>{};

    // High-energy, high-ZCR vocal distress (scream / panic)
    if (rms >= 0.18 && zcr >= 0.10) {
      results['Screaming'] = (0.55 + rms * 1.4).clamp(0.0, 0.96);
    }

    // Sharp transient impact (fall / crash / glass shatter)
    if (peak >= 0.72 && crestFactor >= 5.5) {
      results['Thump, thud'] = (0.50 + peak * 0.45).clamp(0.0, 0.94);
    }

    if (rms >= 0.14) {
      _loudWindowsInRow++;
      if (_loudWindowsInRow >= 3) {
        results['Crying, sobbing'] = 0.65;
      }
    } else {
      _loudWindowsInRow = 0;
    }

    return results;
  }
}

class NoOpSpeechRecognizer implements OnDeviceSpeechRecognizer {
  @override
  Future<String> transcribe(Float32List utterancePcm,
          {String language = 'tr'}) async =>
      '';
}

/// Coordinates live microphone PCM streaming + IMU fall/seizure detection
/// and feeds observations into [MonitoringViewModel].
class ActiveListeningService {
  ActiveListeningService({required this.viewModel})
      : _pipeline = OnDeviceAudioPipeline(
          vad: AcousticEnergyVad(),
          yamnet: RealTimeAcousticClassifier(),
          whisper: NoOpSpeechRecognizer(),
        ),
        _fallDetector = FallAndMotionDetector();

  final MonitoringViewModel viewModel;
  final OnDeviceAudioPipeline _pipeline;
  final FallAndMotionDetector _fallDetector;
  final AudioRecorder _recorder = AudioRecorder();

  StreamSubscription<Uint8List>? _audioSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _tickTimer;
  bool _running = false;

  Future<bool> start() async {
    if (_running) return true;
    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) return false;

    _running = true;

    // 1. Live 16kHz PCM16 microphone stream in RAM (zero disk writes)
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );

    _audioSub = stream.listen((bytes) async {
      final bd = ByteData.sublistView(bytes);
      final sampleCount = bytes.lengthInBytes ~/ 2;
      final pcm = Int16List(sampleCount);
      for (var i = 0; i < sampleCount; i++) {
        pcm[i] = bd.getInt16(i * 2, Endian.little);
      }
      final now = DateTime.now();
      final obsList = await _pipeline.processFrame(pcm, now);
      for (final obs in obsList) {
        await viewModel.ingestObservation(obs, now: now);
      }
    });

    // 2. Live accelerometer stream into FallAndMotionDetector
    _accelSub = accelerometerEventStream().listen((event) async {
      final now = DateTime.now();
      final obsList = _fallDetector.process(
        ImuSample(timestamp: now, ax: event.x, ay: event.y, az: event.z),
      );
      for (final obs in obsList) {
        await viewModel.ingestObservation(obs, now: now);
      }
    });

    // 3. 1-second state-machine tick for graduated Level 1 -> 2 -> 3 -> 4 timers
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      viewModel.evaluateTick(DateTime.now());
    });

    return true;
  }

  Future<void> stop() async {
    _running = false;
    _tickTimer?.cancel();
    await _accelSub?.cancel();
    await _audioSub?.cancel();
    await _recorder.stop();
  }
}
