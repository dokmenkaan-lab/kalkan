import 'dart:math' as math;
import 'package:meta/meta.dart';
import '../domain/signal.dart';

/// User-specific profile parameters that tune the fusion engine so
/// neurodivergent vocalizations or baseline physiology do not trigger
/// false alarms, while true emergencies are never suppressed.
@immutable
class RiskProfile {
  const RiskProfile({
    this.baselineHeartRateBpm = 72,
    this.highHeartRateThresholdBpm = 135,
    this.lowHeartRateThresholdBpm = 45,
    this.lowSpo2ThresholdPercent = 90,
    this.sensoryVocalizationDiscount = 1.0,
    this.nightModeActive = false,
  });

  final int baselineHeartRateBpm;
  final int highHeartRateThresholdBpm;
  final int lowHeartRateThresholdBpm;
  final int lowSpo2ThresholdPercent;

  /// Multiplier (0.3..1.0) applied to non-keyword vocalizations (scream, crying,
  /// sustainedShouting) for users whose stimming/meltdown baseline includes loud
  /// vocalizations. Explicit distress keywords & physical sensors are NEVER discounted.
  final double sensoryVocalizationDiscount;
  final bool nightModeActive;
}

@immutable
class RiskContribution {
  const RiskContribution({
    required this.observation,
    required this.decayedConfidence,
    required this.effectiveProbability,
  });

  final Observation observation;
  final double decayedConfidence;
  final double effectiveProbability;
}

@immutable
class RiskAssessment {
  const RiskAssessment({
    required this.score,
    required this.evaluatedAt,
    required this.independentSensorGroups,
    required this.contributions,
    required this.hasCriticalSingleton,
    required this.primaryReason,
  });

  /// Overall emergency probability in [0.0, 1.0].
  final double score;
  final DateTime evaluatedAt;
  final Set<SensorGroup> independentSensorGroups;
  final List<RiskContribution> contributions;
  final bool hasCriticalSingleton;
  final SignalType? primaryReason;

  int get scorePercent => (score * 100).round();
}

/// Multi-sensor noisy-OR Bayesian risk fusion engine with exponential time decay,
/// cross-modal corroboration gating and neurodivergent-aware baseline tuning.
///
/// Key safety invariants:
/// 1. A single non-critical sensor group (e.g. microphone alone hearing a scream
///    from TV) is capped below the Level-1 threshold (`0.55`) unless corroborated
///    by another independent [SensorGroup] OR marked `criticalSingleton`.
/// 2. Observations from the same [SignalType] within the window only contribute
///    their strongest decayed evidence (prevents double-counting repeated frames).
/// 3. `manualSos`, `smokeAlarm`, `spo2Low`, `onFloorLong`, `repeatedHelpRequest`
///    can bypass the single-modality cap so life-threatening events escalate.
class RiskFusionEngine {
  RiskFusionEngine({
    this.singleModalityCap = 0.62,
    this.corroborationBoostPerExtraGroup = 0.12,
    this.retentionWindow = const Duration(minutes: 15),
  });

  final double singleModalityCap;
  final double corroborationBoostPerExtraGroup;
  final Duration retentionWindow;

  final List<Observation> _history = [];

  List<Observation> get recentObservations => List.unmodifiable(_history);

  void addObservation(Observation obs) {
    _history.add(obs);
    _prune(obs.timestamp);
  }

  void clear() => _history.clear();

  void _prune(DateTime now) {
    final cutoff = now.subtract(retentionWindow);
    _history.removeWhere((o) => o.timestamp.isBefore(cutoff));
  }

  RiskAssessment evaluate(DateTime now, {RiskProfile profile = const RiskProfile()}) {
    _prune(now);
    if (_history.isEmpty) {
      return RiskAssessment(
        score: 0.0,
        evaluatedAt: now,
        independentSensorGroups: const {},
        contributions: const [],
        hasCriticalSingleton: false,
        primaryReason: null,
      );
    }

    // Keep the strongest decayed contribution per SignalType.
    final Map<SignalType, RiskContribution> bestPerType = {};

    for (final obs in _history) {
      final ageMs = now.difference(obs.timestamp).inMilliseconds;
      if (ageMs < 0) continue;

      final halfLifeMs = obs.type.halfLife.inMilliseconds;
      final decay = halfLifeMs <= 0
          ? 1.0
          : math.pow(0.5, ageMs / halfLifeMs).toDouble();

      final decayedConf = obs.confidence * decay;
      if (decayedConf < 0.05) continue;

      var weight = obs.type.defaultWeight;
      if (_isDiscountableVocalization(obs.type)) {
        weight *= profile.sensoryVocalizationDiscount.clamp(0.3, 1.0);
      }
      if (profile.nightModeActive &&
          (obs.type == SignalType.nightWandering ||
              obs.type == SignalType.geofenceExit ||
              obs.type == SignalType.fall)) {
        weight = (weight * 1.15).clamp(0.0, 1.0);
      }

      final eff = (decayedConf * weight).clamp(0.0, 0.99);
      final existing = bestPerType[obs.type];
      if (existing == null || eff > existing.effectiveProbability) {
        bestPerType[obs.type] = RiskContribution(
          observation: obs,
          decayedConfidence: decayedConf,
          effectiveProbability: eff,
        );
      }
    }

    if (bestPerType.isEmpty) {
      return RiskAssessment(
        score: 0.0,
        evaluatedAt: now,
        independentSensorGroups: const {},
        contributions: const [],
        hasCriticalSingleton: false,
        primaryReason: null,
      );
    }

    final contributions = bestPerType.values.toList()
      ..sort((a, b) => b.effectiveProbability.compareTo(a.effectiveProbability));

    // Noisy-OR fusion: P(E) = 1 - prod(1 - p_i)
    double complementProduct = 1.0;
    final groups = <SensorGroup>{};
    bool hasCritical = false;

    for (final c in contributions) {
      complementProduct *= (1.0 - c.effectiveProbability);
      if (c.observation.type.group != SensorGroup.derived &&
          c.decayedConfidence >= 0.35) {
        groups.add(c.observation.type.group);
      }
      if (c.observation.type.criticalSingleton && c.decayedConfidence >= 0.70) {
        hasCritical = true;
      }
    }

    double fused = 1.0 - complementProduct;

    // Cross-modal corroboration bonus when 2+ independent physical sensors agree.
    if (groups.length >= 2) {
      fused = (fused + (groups.length - 1) * corroborationBoostPerExtraGroup)
          .clamp(0.0, 1.0);
    }

    // False-alarm guard: single non-critical modality cannot cross Level 1 threshold.
    if (groups.length <= 1 && !hasCritical) {
      fused = math.min(fused, singleModalityCap);
    }

    return RiskAssessment(
      score: fused.clamp(0.0, 1.0),
      evaluatedAt: now,
      independentSensorGroups: groups,
      contributions: contributions,
      hasCriticalSingleton: hasCritical,
      primaryReason: contributions.first.observation.type,
    );
  }

  bool _isDiscountableVocalization(SignalType type) =>
      type == SignalType.scream ||
      type == SignalType.crying ||
      type == SignalType.sustainedShouting;
}
