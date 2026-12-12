import 'package:meta/meta.dart';
import '../domain/signal.dart';
import 'risk_fusion_engine.dart';

/// 4-level graduated alarm state machine.
enum AlarmLevel {
  idle(0),
  level1CheckIn(1), // Soft notification: "Kötü durumda mısın?" (wait 15s)
  level2GentleAlert(2), // Vibration + calm voice: "İyiysen iptal et." (wait 20s)
  level3ContactAlert(3), // Call trusted contacts + SMS + GPS (wait 30s)
  level4Emergency(4); // 112 guidance / E112 integration + live location + 30s summary

  const AlarmLevel(this.code);
  final int code;
}

/// Side-effect commands emitted by the pure state machine for the host
/// platform (Flutter / Android / iOS / Watch) to execute.
sealed class AlarmAction {
  const AlarmAction();
}

class ShowCheckInPromptAction extends AlarmAction {
  const ShowCheckInPromptAction({required this.assessment});
  final RiskAssessment assessment;
}

class TriggerGentleSensoryAlertAction extends AlarmAction {
  const TriggerGentleSensoryAlertAction({required this.assessment});
  final RiskAssessment assessment;
}

class NotifyTrustedContactsAction extends AlarmAction {
  const NotifyTrustedContactsAction({required this.assessment});
  final RiskAssessment assessment;
}

class TriggerEmergencyServicesAction extends AlarmAction {
  const TriggerEmergencyServicesAction({
    required this.assessment,
    required this.includeThirtySecondSummary,
  });
  final RiskAssessment assessment;
  final bool includeThirtySecondSummary;
}

class CancelAllAlertsAction extends AlarmAction {
  const CancelAllAlertsAction({required this.reason});
  final String reason;
}

@immutable
class AlarmTransition {
  const AlarmTransition({
    required this.previousLevel,
    required this.currentLevel,
    required this.actions,
  });

  final AlarmLevel previousLevel;
  final AlarmLevel currentLevel;
  final List<AlarmAction> actions;

  bool get changed => previousLevel != currentLevel;
}

@immutable
class AlarmPolicyConfig {
  const AlarmPolicyConfig({
    this.level1Threshold = 0.55,
    this.immediateLevel3Threshold = 0.90,
    this.level1Duration = const Duration(seconds: 15),
    this.level2Duration = const Duration(seconds: 20),
    this.level3Duration = const Duration(seconds: 30),
    this.cancelCooldown = const Duration(seconds: 45),
  });

  final double level1Threshold;
  final double immediateLevel3Threshold;
  final Duration level1Duration;
  final Duration level2Duration;
  final Duration level3Duration;
  final Duration cancelCooldown;
}

/// Deterministic, side-effect-free alarm escalation state machine.
class AlarmStateMachine {
  AlarmStateMachine({this.config = const AlarmPolicyConfig()});

  final AlarmPolicyConfig config;

  AlarmLevel _level = AlarmLevel.idle;
  DateTime? _enteredAt;
  DateTime? _cooldownUntil;
  RiskAssessment? _lastAssessment;

  AlarmLevel get level => _level;
  DateTime? get enteredAt => _enteredAt;
  RiskAssessment? get lastAssessment => _lastAssessment;

  /// Advances state based on current [assessment] and wall-clock [now].
  AlarmTransition tick(RiskAssessment assessment, DateTime now) {
    _lastAssessment = assessment;
    final prev = _level;
    final actions = <AlarmAction>[];

    // Manual SOS jumps immediately to Level 3 (contacts) and skips check-in,
    // bypassing any cancel cooldown because user explicitly asked for help.
    final isManualSos = assessment.contributions.any(
      (c) =>
          c.observation.type == SignalType.manualSos &&
          c.decayedConfidence >= 0.9,
    );

    if (isManualSos && _level.code < AlarmLevel.level3ContactAlert.code) {
      _level = AlarmLevel.level3ContactAlert;
      _enteredAt = now;
      _cooldownUntil = null;
      actions.add(NotifyTrustedContactsAction(assessment: assessment));
      return AlarmTransition(
        previousLevel: prev,
        currentLevel: _level,
        actions: actions,
      );
    }

    // Respect post-cancellation cooldown unless a critical singleton occurs.
    if (_level == AlarmLevel.idle &&
        _cooldownUntil != null &&
        now.isBefore(_cooldownUntil!) &&
        !assessment.hasCriticalSingleton) {
      return AlarmTransition(
        previousLevel: prev,
        currentLevel: _level,
        actions: const [],
      );
    }

    switch (_level) {
      case AlarmLevel.idle:
        if (assessment.score >= config.level1Threshold) {
          _level = AlarmLevel.level1CheckIn;
          _enteredAt = now;
          actions.add(ShowCheckInPromptAction(assessment: assessment));
        }
        break;

      case AlarmLevel.level1CheckIn:
        final elapsed = now.difference(_enteredAt!);
        // Severe multi-sensor emergency can fast-track after a brief 5s grace
        // or wait the full 15s for standard cases.
        final wait = assessment.score >= config.immediateLevel3Threshold
            ? const Duration(seconds: 5)
            : config.level1Duration;
        if (elapsed >= wait) {
          _level = AlarmLevel.level2GentleAlert;
          _enteredAt = now;
          actions.add(TriggerGentleSensoryAlertAction(assessment: assessment));
        }
        break;

      case AlarmLevel.level2GentleAlert:
        if (now.difference(_enteredAt!) >= config.level2Duration) {
          _level = AlarmLevel.level3ContactAlert;
          _enteredAt = now;
          actions.add(NotifyTrustedContactsAction(assessment: assessment));
        }
        break;

      case AlarmLevel.level3ContactAlert:
        if (now.difference(_enteredAt!) >= config.level3Duration) {
          _level = AlarmLevel.level4Emergency;
          _enteredAt = now;
          actions.add(
            TriggerEmergencyServicesAction(
              assessment: assessment,
              includeThirtySecondSummary: true,
            ),
          );
        }
        break;

      case AlarmLevel.level4Emergency:
        // Remains active until user or trusted caregiver acknowledges/cancels.
        break;
    }

    return AlarmTransition(
      previousLevel: prev,
      currentLevel: _level,
      actions: actions,
    );
  }

  /// User taps "İyiyim" (I am okay) or caregiver cancels.
  AlarmTransition cancelByUser(DateTime now, {String reason = 'user_ok'}) {
    final prev = _level;
    _level = AlarmLevel.idle;
    _enteredAt = null;
    _cooldownUntil = now.add(config.cancelCooldown);
    return AlarmTransition(
      previousLevel: prev,
      currentLevel: _level,
      actions: [CancelAllAlertsAction(reason: reason)],
    );
  }
}
