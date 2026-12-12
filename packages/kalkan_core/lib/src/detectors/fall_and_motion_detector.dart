import 'dart:math' as math;
import 'package:meta/meta.dart';
import '../domain/signal.dart';

@immutable
class ImuSample {
  const ImuSample({
    required this.timestamp,
    required this.ax,
    required this.ay,
    required this.az,
    this.gx = 0.0,
    this.gy = 0.0,
    this.gz = 0.0,
  });

  final DateTime timestamp;
  final double ax;
  final double ay;
  final double az;
  final double gx;
  final double gy;
  final double gz;

  double get accelMagnitude => math.sqrt(ax * ax + ay * ay + az * az);
  double get gyroMagnitude => math.sqrt(gx * gx + gy * gy + gz * gz);
}

enum _FallPhase { monitoring, freeFallDetected, impactDetected }

/// Two-phase threshold + post-impact immobility fall detector (~50 Hz IMU).
///
/// Phase 1: Free-fall dip (< 5.5 m/s²) OR sudden rotational jerk.
/// Phase 2: High-G impact (> 22.0 m/s²) within 800 ms.
/// Phase 3: Post-impact stillness (< 1.5 m/s² variance from 9.81) for 4 seconds.
///
/// Emits [SignalType.fall] immediately upon impact+stillness, and
/// [SignalType.onFloorLong] if stillness persists for [onFloorDuration].
class FallAndMotionDetector {
  FallAndMotionDetector({
    this.freeFallThreshold = 5.5,
    this.impactThreshold = 22.0,
    this.stillnessBand = 1.6,
    this.postImpactStillnessDuration = const Duration(seconds: 4),
    this.onFloorDuration = const Duration(seconds: 90),
    this.seizureWindow = const Duration(seconds: 8),
  });

  final double freeFallThreshold;
  final double impactThreshold;
  final double stillnessBand;
  final Duration postImpactStillnessDuration;
  final Duration onFloorDuration;
  final Duration seizureWindow;

  _FallPhase _phase = _FallPhase.monitoring;
  DateTime? _freeFallAt;
  DateTime? _impactAt;
  DateTime? _stillSince;
  bool _fallEmittedForCurrentImpact = false;
  bool _onFloorEmitted = false;

  // Rolling peak-crossing counter for seizure-like rhythmic tremor (3-7 Hz).
  final List<DateTime> _highFreqPeaks = [];

  List<Observation> process(ImuSample sample) {
    final out = <Observation>[];
    final mag = sample.accelMagnitude;
    final now = sample.timestamp;

    // 1. Fall detection state machine
    switch (_phase) {
      case _FallPhase.monitoring:
        if (mag < freeFallThreshold) {
          _phase = _FallPhase.freeFallDetected;
          _freeFallAt = now;
        } else if (mag > impactThreshold * 1.25) {
          // Direct hard impact without long free-fall (e.g. slipping onto floor).
          _phase = _FallPhase.impactDetected;
          _impactAt = now;
          _stillSince = null;
          _fallEmittedForCurrentImpact = false;
          _onFloorEmitted = false;
        }
        break;

      case _FallPhase.freeFallDetected:
        if (now.difference(_freeFallAt!) > const Duration(milliseconds: 900)) {
          _phase = _FallPhase.monitoring;
        } else if (mag >= impactThreshold) {
          _phase = _FallPhase.impactDetected;
          _impactAt = now;
          _stillSince = null;
          _fallEmittedForCurrentImpact = false;
          _onFloorEmitted = false;
        }
        break;

      case _FallPhase.impactDetected:
        final isStill = (mag - 9.81).abs() <= stillnessBand &&
            sample.gyroMagnitude < 0.8;
        if (isStill) {
          _stillSince ??= now;
          final stillFor = now.difference(_stillSince!);
          if (!_fallEmittedForCurrentImpact &&
              stillFor >= postImpactStillnessDuration) {
            _fallEmittedForCurrentImpact = true;
            out.add(Observation(
              type: SignalType.fall,
              confidence: 0.90,
              timestamp: now,
              metadata: const {'post_impact_still': true},
            ));
            out.add(Observation(
              type: SignalType.immobility,
              confidence: 0.80,
              timestamp: now,
            ));
          } else if (_fallEmittedForCurrentImpact &&
              !_onFloorEmitted &&
              now.difference(_impactAt!) >= onFloorDuration) {
            _onFloorEmitted = true;
            out.add(Observation(
              type: SignalType.onFloorLong,
              confidence: 0.92,
              timestamp: now,
              metadata: {'seconds_down': now.difference(_impactAt!).inSeconds},
            ));
          }
        } else if (mag > 14.0 &&
            now.difference(_impactAt!) > const Duration(seconds: 2)) {
          // User stood up / resumed vigorous movement -> reset.
          _phase = _FallPhase.monitoring;
        }
        break;
    }

    // 2. Seizure-like sustained rhythmic oscillation check (3-7 Hz high-G peaks)
    if ((mag - 9.81).abs() > 6.5) {
      _highFreqPeaks.add(now);
    }
    final cutoff = now.subtract(seizureWindow);
    _highFreqPeaks.removeWhere((t) => t.isBefore(cutoff));
    // At least 24 high-G oscillations in 8s (~3 Hz sustained)
    if (_highFreqPeaks.length >= 24) {
      _highFreqPeaks.clear();
      out.add(Observation(
        type: SignalType.seizureMotion,
        confidence: 0.86,
        timestamp: now,
      ));
    }

    return out;
  }
}
