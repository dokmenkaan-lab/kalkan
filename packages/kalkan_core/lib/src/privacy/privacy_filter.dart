import 'package:meta/meta.dart';
import '../domain/signal.dart';
import '../engine/alarm_state_machine.dart';
import '../engine/risk_fusion_engine.dart';

/// User-controlled KVKK/GDPR data sharing consent flags.
/// Defaults favor emergency safety while strictly excluding raw media.
@immutable
class SharingConsent {
  const SharingConsent({
    this.shareGpsLocation = true,
    this.shareBatteryLevel = true,
    this.shareRiskScore = true,
    this.shareDetectedSoundLabel = true,
    this.shareFallStatus = true,
    this.shareLastMovementTime = true,
    this.shareNetworkStatus = true,
    this.shareThirtySecondSummary = true,
  });

  final bool shareGpsLocation;
  final bool shareBatteryLevel;
  final bool shareRiskScore;
  final bool shareDetectedSoundLabel;
  final bool shareFallStatus;
  final bool shareLastMovementTime;
  final bool shareNetworkStatus;
  final bool shareThirtySecondSummary;
}

@immutable
class DeviceTelemetrySnapshot {
  const DeviceTelemetrySnapshot({
    required this.timestamp,
    required this.batteryPercent,
    required this.internetStatus,
    this.latitude,
    this.longitude,
    this.lastMovementAt,
  });

  final DateTime timestamp;
  final int batteryPercent;
  final String internetStatus; // e.g. "wifi", "cellular", "offline_sms_only"
  final double? latitude;
  final double? longitude;
  final DateTime? lastMovementAt;
}

/// Builds a strictly minimized, consent-filtered alert payload.
/// Raw audio, raw transcripts, and camera frames are NEVER included.
class AlertPayloadBuilder {
  const AlertPayloadBuilder._();

  static Map<String, Object?> build({
    required AlarmLevel level,
    required RiskAssessment assessment,
    required DeviceTelemetrySnapshot telemetry,
    required SharingConsent consent,
  }) {
    final payload = <String, Object?>{
      'alarmLevel': level.code,
      'timestampUtc': telemetry.timestamp.toUtc().toIso8601String(),
      'detectedEvent': assessment.primaryReason?.name ?? 'unknown',
    };

    if (consent.shareGpsLocation &&
        telemetry.latitude != null &&
        telemetry.longitude != null) {
      final lat = telemetry.latitude!.toStringAsFixed(6);
      final lng = telemetry.longitude!.toStringAsFixed(6);
      payload['gps'] = {'lat': telemetry.latitude, 'lng': telemetry.longitude};
      payload['googleMapsUrl'] = 'https://maps.google.com/?q=$lat,$lng';
    }

    if (consent.shareBatteryLevel) {
      payload['batteryPercent'] = telemetry.batteryPercent.clamp(0, 100);
    }

    if (consent.shareRiskScore) {
      payload['riskScorePercent'] = assessment.scorePercent;
    }

    if (consent.shareDetectedSoundLabel) {
      final soundTypes = assessment.contributions
          .where((c) => c.observation.type.group == SensorGroup.microphone)
          .map((c) => c.observation.type.name)
          .toList();
      payload['soundTypes'] = soundTypes;
    }

    if (consent.shareFallStatus) {
      payload['fallDetected'] = assessment.contributions.any(
        (c) =>
            c.observation.type == SignalType.fall ||
            c.observation.type == SignalType.onFloorLong,
      );
    }

    if (consent.shareLastMovementTime && telemetry.lastMovementAt != null) {
      payload['lastMovementUtc'] =
          telemetry.lastMovementAt!.toUtc().toIso8601String();
    }

    if (consent.shareNetworkStatus) {
      payload['internetStatus'] = telemetry.internetStatus;
    }

    if (consent.shareThirtySecondSummary && level == AlarmLevel.level4Emergency) {
      payload['thirtySecondSummary'] = assessment.contributions
          .map((c) => {
                'signal': c.observation.type.name,
                'confidencePercent': (c.decayedConfidence * 100).round(),
                'atUtc': c.observation.timestamp.toUtc().toIso8601String(),
              })
          .toList();
    }

    return payload;
  }
}
