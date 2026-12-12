import 'package:kalkan_core/kalkan_core.dart';
import 'package:test/test.dart';

void main() {
  group('RiskFusionEngine', () {
    test('caps single non-critical microphone scream at soft Level 1 range',
        () {
      final engine = RiskFusionEngine();
      final now = DateTime.utc(2026, 12, 12, 18, 0, 0);

      engine.addObservation(Observation(
        type: SignalType.scream,
        confidence: 0.92,
        timestamp: now,
      ));

      final assessment = engine.evaluate(now);
      expect(assessment.independentSensorGroups, {SensorGroup.microphone});
      expect(assessment.hasCriticalSingleton, isFalse);
      expect(assessment.score, lessThanOrEqualTo(0.62));
    });

    test('corroborated scream + fall + immobility exceeds 0.90', () {
      final engine = RiskFusionEngine();
      final now = DateTime.utc(2026, 12, 12, 18, 0, 0);

      engine.addObservation(Observation(
        type: SignalType.scream,
        confidence: 0.92,
        timestamp: now,
      ));
      engine.addObservation(Observation(
        type: SignalType.fall,
        confidence: 0.88,
        timestamp: now.add(const Duration(seconds: 1)),
      ));
      engine.addObservation(Observation(
        type: SignalType.immobility,
        confidence: 0.95,
        timestamp: now.add(const Duration(seconds: 5)),
      ));

      final assessment = engine.evaluate(now.add(const Duration(seconds: 6)));
      expect(assessment.independentSensorGroups.length, 2);
      expect(assessment.score, greaterThan(0.90));
    });

    test('critical singleton smokeAlarm bypasses single-modality cap', () {
      final engine = RiskFusionEngine();
      final now = DateTime.utc(2026, 12, 12, 18, 0, 0);

      engine.addObservation(Observation(
        type: SignalType.smokeAlarm,
        confidence: 0.95,
        timestamp: now,
      ));

      final assessment = engine.evaluate(now);
      expect(assessment.hasCriticalSingleton, isTrue);
      expect(assessment.score, greaterThan(0.75));
    });
  });

  group('AlarmStateMachine', () {
    test('escalates Level 1 -> 2 -> 3 -> 4 when unacknowledged', () {
      final sm = AlarmStateMachine();
      final t0 = DateTime.utc(2026, 12, 12, 18, 0, 0);
      final assessment = RiskAssessment(
        score: 0.72,
        evaluatedAt: t0,
        independentSensorGroups: {
          SensorGroup.microphone,
          SensorGroup.inertial,
        },
        contributions: const [],
        hasCriticalSingleton: false,
        primaryReason: SignalType.fall,
      );

      final tr1 = sm.tick(assessment, t0);
      expect(tr1.currentLevel, AlarmLevel.level1CheckIn);
      expect(tr1.actions.single, isA<ShowCheckInPromptAction>());

      final tr2 = sm.tick(assessment, t0.add(const Duration(seconds: 15)));
      expect(tr2.currentLevel, AlarmLevel.level2GentleAlert);
      expect(tr2.actions.single, isA<TriggerGentleSensoryAlertAction>());

      final tr3 = sm.tick(assessment, t0.add(const Duration(seconds: 35)));
      expect(tr3.currentLevel, AlarmLevel.level3ContactAlert);
      expect(tr3.actions.single, isA<NotifyTrustedContactsAction>());

      final tr4 = sm.tick(assessment, t0.add(const Duration(seconds: 65)));
      expect(tr4.currentLevel, AlarmLevel.level4Emergency);
      expect(tr4.actions.single, isA<TriggerEmergencyServicesAction>());
    });

    test('user cancellation resets to idle and applies cooldown', () {
      final sm = AlarmStateMachine();
      final t0 = DateTime.utc(2026, 12, 12, 18, 0, 0);
      final assessment = RiskAssessment(
        score: 0.70,
        evaluatedAt: t0,
        independentSensorGroups: {SensorGroup.microphone, SensorGroup.inertial},
        contributions: const [],
        hasCriticalSingleton: false,
        primaryReason: SignalType.fall,
      );

      sm.tick(assessment, t0);
      final cancel = sm.cancelByUser(t0.add(const Duration(seconds: 5)));
      expect(cancel.currentLevel, AlarmLevel.idle);

      final duringCooldown =
          sm.tick(assessment, t0.add(const Duration(seconds: 10)));
      expect(duringCooldown.currentLevel, AlarmLevel.idle);
    });
  });

  group('FallAndMotionDetector', () {
    test('detects free-fall -> impact -> 4s stillness', () {
      final detector = FallAndMotionDetector();
      final t0 = DateTime.utc(2026, 12, 12, 18, 0, 0);

      // Free-fall
      expect(
        detector.process(ImuSample(timestamp: t0, ax: 1.0, ay: 1.0, az: 1.0)),
        isEmpty,
      );
      // Impact (> 22 m/s^2)
      expect(
        detector.process(ImuSample(
            timestamp: t0.add(const Duration(milliseconds: 250)),
            ax: 0.0,
            ay: 26.0,
            az: 0.0)),
        isEmpty,
      );
      // Stillness samples for 4.5s
      final emitted = <Observation>[];
      for (var ms = 500; ms <= 5000; ms += 500) {
        emitted.addAll(detector.process(ImuSample(
          timestamp: t0.add(Duration(milliseconds: ms)),
          ax: 0.0,
          ay: 0.0,
          az: 9.81,
        )));
      }
      expect(emitted.any((o) => o.type == SignalType.fall), isTrue);
      expect(emitted.any((o) => o.type == SignalType.immobility), isTrue);
    });
  });

  group('DistressKeywordMatcher', () {
    test('normalizes Turkish characters and flags repeated help requests', () {
      final matcher = DistressKeywordMatcher();
      final t0 = DateTime.utc(2026, 12, 12, 18, 0, 0);

      final h1 = matcher.matchTranscript('İmdat, yardım edin!', t0);
      expect(h1.first.type, SignalType.distressKeyword);

      matcher.matchTranscript('Canım yanıyor', t0.add(const Duration(seconds: 5)));
      final h3 = matcher.matchTranscript(
          'Nefes alamıyorum!', t0.add(const Duration(seconds: 10)));
      expect(h3.any((o) => o.type == SignalType.repeatedHelpRequest), isTrue);
    });
  });

  group('AlertPayloadBuilder', () {
    test('excludes GPS and soundTypes when user revokes consent', () {
      final now = DateTime.utc(2026, 12, 12, 18, 0, 0);
      final payload = AlertPayloadBuilder.build(
        level: AlarmLevel.level4Emergency,
        assessment: RiskAssessment(
          score: 0.95,
          evaluatedAt: now,
          independentSensorGroups: {SensorGroup.microphone, SensorGroup.inertial},
          contributions: [
            RiskContribution(
              observation: Observation(
                  type: SignalType.scream, confidence: 0.9, timestamp: now),
              decayedConfidence: 0.9,
              effectiveProbability: 0.6,
            ),
          ],
          hasCriticalSingleton: false,
          primaryReason: SignalType.fall,
        ),
        telemetry: DeviceTelemetrySnapshot(
          timestamp: now,
          batteryPercent: 42,
          internetStatus: 'cellular',
          latitude: 41.0082,
          longitude: 28.9784,
          lastMovementAt: now.subtract(const Duration(minutes: 2)),
        ),
        consent: const SharingConsent(
          shareGpsLocation: false,
          shareDetectedSoundLabel: false,
        ),
      );

      expect(payload.containsKey('gps'), isFalse);
      expect(payload.containsKey('googleMapsUrl'), isFalse);
      expect(payload.containsKey('soundTypes'), isFalse);
      expect(payload['batteryPercent'], 42);
      expect(payload['thirtySecondSummary'], isNotNull);
    });
  });
}
