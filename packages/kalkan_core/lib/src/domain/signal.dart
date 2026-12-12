import 'package:meta/meta.dart';

/// Physical sensor family that produced an observation.
///
/// Corroboration rules count *independent* sensor groups: a scream and the
/// word "imdat" both come from the microphone and therefore count as ONE
/// group. [SensorGroup.derived] never counts as independent evidence.
enum SensorGroup { microphone, inertial, physiological, location, camera, user, derived }

/// Every situation the system can observe.
///
/// [defaultWeight]  : prior evidential strength (0..1) of a fully confident
///                    observation of this type.
/// [halfLife]       : how fast the evidence decays after it was observed.
/// [criticalSingleton]: may exceed the single-modality cap on its own
///                    (e.g. smoke alarm, very low SpO₂, manual SOS).
enum SignalType {
  // ---- Human voice (microphone) -------------------------------------------
  distressKeyword(SensorGroup.microphone, 0.75, Duration(seconds: 60)),
  scream(SensorGroup.microphone, 0.65, Duration(seconds: 45)),
  crying(SensorGroup.microphone, 0.35, Duration(seconds: 60)),
  panicVocalization(SensorGroup.microphone, 0.55, Duration(seconds: 45)),
  hyperventilationSound(SensorGroup.microphone, 0.50, Duration(seconds: 60)),
  sustainedShouting(SensorGroup.microphone, 0.45, Duration(seconds: 90)),
  repeatedHelpRequest(SensorGroup.microphone, 0.85, Duration(seconds: 120),
      criticalSingleton: true),

  // ---- Environmental sounds (microphone) ------------------------------------
  glassBreak(SensorGroup.microphone, 0.55, Duration(seconds: 60)),
  gunshot(SensorGroup.microphone, 0.80, Duration(seconds: 90)),
  explosion(SensorGroup.microphone, 0.80, Duration(seconds: 90)),
  smokeAlarm(SensorGroup.microphone, 0.85, Duration(seconds: 120),
      criticalSingleton: true),
  babyCrying(SensorGroup.microphone, 0.20, Duration(seconds: 60)),
  heavyImpactSound(SensorGroup.microphone, 0.50, Duration(seconds: 45)),
  metalCrash(SensorGroup.microphone, 0.45, Duration(seconds: 45)),
  furnitureFall(SensorGroup.microphone, 0.45, Duration(seconds: 45)),
  prolongedSilence(SensorGroup.microphone, 0.30, Duration(minutes: 5)),

  // ---- Motion (accelerometer / gyroscope) ---------------------------------
  fall(SensorGroup.inertial, 0.85, Duration(minutes: 3)),
  immobility(SensorGroup.inertial, 0.60, Duration(minutes: 2)),
  onFloorLong(SensorGroup.inertial, 0.85, Duration(minutes: 5),
      criticalSingleton: true),
  seizureMotion(SensorGroup.inertial, 0.85, Duration(minutes: 3)),
  agitation(SensorGroup.inertial, 0.35, Duration(seconds: 90)),

  // ---- Physiology (smartwatch) ------------------------------------------
  heartRateHigh(SensorGroup.physiological, 0.50, Duration(minutes: 2)),
  heartRateLow(SensorGroup.physiological, 0.70, Duration(minutes: 2)),
  heartRhythmIrregular(SensorGroup.physiological, 0.50, Duration(minutes: 3)),
  spo2Low(SensorGroup.physiological, 0.85, Duration(minutes: 3),
      criticalSingleton: true),

  // ---- Behavioural / contextual ------------------------------------------
  stressIndicator(SensorGroup.derived, 0.30, Duration(minutes: 2)),
  recurringCrisisPattern(SensorGroup.derived, 0.40, Duration(minutes: 10)),
  geofenceExit(SensorGroup.location, 0.40, Duration(minutes: 10)),
  nightWandering(SensorGroup.location, 0.40, Duration(minutes: 10)),
  cameraPersonDown(SensorGroup.camera, 0.80, Duration(minutes: 2)),

  // ---- Explicit user action ---------------------------------------------
  manualSos(SensorGroup.user, 1.0, Duration(minutes: 30), criticalSingleton: true);

  const SignalType(this.group, this.defaultWeight, this.halfLife,
      {this.criticalSingleton = false});

  final SensorGroup group;
  final double defaultWeight;
  final Duration halfLife;
  final bool criticalSingleton;
}

/// A single, already-classified observation. Contains NO raw audio/video –
/// only a label, a confidence and optional non-identifying metadata
/// (e.g. `{"keyword": "imdat"}` or `{"spo2": 86}`).
@immutable
class Observation {
  Observation({
    required this.type,
    required double confidence,
    required this.timestamp,
    this.metadata = const {},
  }) : confidence = confidence.clamp(0.0, 1.0).toDouble();

  final SignalType type;
  final double confidence;
  final DateTime timestamp;
  final Map<String, Object> metadata;

  @override
  String toString() =>
      'Observation(${type.name}, ${(confidence * 100).toStringAsFixed(0)}%, $timestamp)';
}
