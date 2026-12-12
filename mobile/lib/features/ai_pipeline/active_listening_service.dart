import 'dart:async';
import 'package:kalkan_core/kalkan_core.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../monitoring/presentation/monitoring_view_model.dart';

/// Coordinates continuous on-device speech/keyword recognition + live sound
/// level + IMU fall/seizure detection, feeding [MonitoringViewModel].
class ActiveListeningService {
  ActiveListeningService({required this.viewModel})
      : _keywordMatcher = DistressKeywordMatcher(),
        _fallDetector = FallAndMotionDetector();

  final MonitoringViewModel viewModel;
  final DistressKeywordMatcher _keywordMatcher;
  final FallAndMotionDetector _fallDetector;
  final SpeechToText _speech = SpeechToText();

  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _tickTimer;
  Timer? _restartTimer;
  bool _running = false;
  bool _speechAvailable = false;
  String _lastProcessedTranscript = '';
  int _loudFrames = 0;

  Future<bool> start() async {
    if (_running) return true;
    _running = true;

    _speechAvailable = await _speech.initialize(
      onStatus: (status) {
        if (!_running) return;
        if (status == 'done' || status == 'notListening') {
          _scheduleRestart();
        }
      },
      onError: (_) {
        if (!_running) return;
        _scheduleRestart();
      },
    );

    viewModel.updateListeningStatus(active: _speechAvailable);

    if (_speechAvailable) {
      await _startListeningCycle();
    }

    // Live accelerometer stream into FallAndMotionDetector
    _accelSub = accelerometerEventStream().listen((event) async {
      final now = DateTime.now();
      final obsList = _fallDetector.process(
        ImuSample(timestamp: now, ax: event.x, ay: event.y, az: event.z),
      );
      for (final obs in obsList) {
        await viewModel.ingestObservation(obs, now: now);
      }
    });

    // 1-second state-machine tick for graduated Level 1 -> 2 -> 3 -> 4 timers
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      viewModel.evaluateTick(DateTime.now());
    });

    return _speechAvailable;
  }

  Future<void> _startListeningCycle() async {
    if (!_running || !_speechAvailable || _speech.isListening) return;
    _lastProcessedTranscript = '';
    await _speech.listen(
      onResult: (result) async {
        final words = result.recognizedWords.trim();
        if (words.isEmpty || words == _lastProcessedTranscript) return;
        _lastProcessedTranscript = words;
        viewModel.updateLiveTranscript(words);

        final now = DateTime.now();
        final hits = _keywordMatcher.matchTranscript(words, now);
        for (final obs in hits) {
          await viewModel.ingestObservation(obs, now: now);
        }
      },
      onSoundLevelChange: (levelDb) async {
        // Android SpeechRecognizer reports dB roughly in [-2, 10+]
        final normalized = ((levelDb + 2.0) / 12.0).clamp(0.0, 1.0);
        viewModel.updateSoundLevel(normalized);

        if (normalized >= 0.85) {
          _loudFrames++;
          if (_loudFrames >= 4) {
            _loudFrames = 0;
            final now = DateTime.now();
            await viewModel.ingestObservation(
              Observation(
                type: SignalType.scream,
                confidence: 0.90,
                timestamp: now,
              ),
              now: now,
            );
          }
        } else {
          _loudFrames = 0;
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 4),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  void _scheduleRestart() {
    _restartTimer?.cancel();
    _restartTimer = Timer(const Duration(milliseconds: 300), () {
      _startListeningCycle();
    });
  }

  Future<void> stop() async {
    _running = false;
    _restartTimer?.cancel();
    _tickTimer?.cancel();
    await _accelSub?.cancel();
    await _speech.stop();
    viewModel.updateListeningStatus(active: false);
  }
}
